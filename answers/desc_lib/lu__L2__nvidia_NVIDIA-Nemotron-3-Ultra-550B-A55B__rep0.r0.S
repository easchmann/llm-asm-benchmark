.section .rodata
.align 16
abs_mask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x7FFFFFFFFFFFFFFF

.section .text
.globl lu
.type lu, @function
lu:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx          # n
    mov     %rdx, %r15          # ipiv
    mov     $0, %r13            # first_zero = 0
    lea     (%rbx,%rbx,8), %r14 # row_stride = n * 8 (bytes) (n*8 = n*8, but we need n*8? Actually row_stride = n * sizeof(double) = n*8. So n*8. But we computed n*9? Wait: lea (%rbx,%rbx,8) = rbx + 8*rbx = 9*rbx. That's wrong.
    # Correct: row_stride = n * 8. So we can do: shl $3, %rbx? But we need n in rbx. Let's compute row_stride in a register.
    # We'll keep n in rbx, compute row_stride = n * 8 in r14.
    mov     %rbx, %r14
    shl     $3, %r14            # r14 = n * 8

    xor     %r12, %r12          # k = 0

.outer_loop:
    cmp     %r12, %rbx
    jge     .done

    # Pivot search for column k
    # max_idx = k, max_val = 0.0
    mov     %r12, %rdx          # max_idx = k
    xorpd   %xmm0, %xmm0        # max_val = 0.0
    mov     %r12, %rax          # i = k

.pivot_loop:
    cmp     %rax, %rbx
    jge     .pivot_done

    # address of A[i][k] = A + i*row_stride + k*8
    mov     %rax, %rcx
    imul    %r14, %rcx          # i * row_stride
    lea     (%rsi,%rcx,%r12,8), %rcx  # rcx = A + i*row_stride + k*8
    movsd   (%rcx), %xmm1       # load A[i][k]
    andpd   abs_mask(%rip), %xmm1  # absolute value
    ucomisd %xmm0, %xmm1        # compare max_val (xmm0) with |A[i][k]| (xmm1)
    jbe     .not_greater        # if max_val >= |A[i][k]| (or unordered), don't update
    movsd   %xmm1, %xmm0        # max_val = |A[i][k]|
    mov     %rax, %rdx          # max_idx = i
.not_greater:
    inc     %rax
    jmp     .pivot_loop

.pivot_done:
    # Store ipiv[k] = max_idx
    mov     %rdx, (%r15,%r12,8)

    # Check if max_val is zero
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .zero_pivot

    # Non-zero pivot: swap rows k and max_idx if different
    cmp     %rdx, %r12
    je      .no_swap

    # row_k = A + k*row_stride
    # row_p = A + max_idx*row_stride
    mov     %r12, %rax
    imul    %r14, %rax
    lea     (%rsi,%rax), %r8    # r8 = row_k
    mov     %rdx, %rax
    imul    %r14, %rax
    lea     (%rsi,%rax), %r9    # r9 = row_p

    # Vectorized swap (4 doubles per iteration)
    mov     %rbx, %rcx
    shr     $2, %rcx            # n/4
    test    %rcx, %rcx
    jz      .swap_remainder
.swap_vec_loop:
    vmovupd (%r8), %ymm0
    vmovupd (%r9), %ymm1
    vmovupd %ymm1, (%r8)
    vmovupd %ymm0, (%r9)
    add     $32, %r8
    add     $32, %r9
    dec     %rcx
    jnz     .swap_vec_loop

.swap_remainder:
    mov     %rbx, %rcx
    and     $3, %rcx            # n % 4
    test    %rcx, %rcx
    jz      .no_swap
    mov     %rcx, %rax
.swap_scalar_loop:
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    movsd   %xmm1, (%r8)
    movsd   %xmm0, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rax
    jnz     .swap_scalar_loop

.no_swap:
    # Load pivot value A[k][k] (now at row_k + k*8)
    mov     %r12, %rax
    imul    %r14, %rax
    lea     (%rsi,%rax,%r12,8), %rcx  # rcx = &A[k][k]
    movsd   (%rcx), %xmm2       # pivot

    # Compute multipliers: A[i][k] /= pivot for i = k+1 .. n-1
    mov     %r12, %rax
    inc     %rax                # i = k+1
.div_loop:
    cmp     %rax, %rbx
    jge     .div_done
    mov     %rax, %rcx
    imul    %r14, %rcx
    lea     (%rsi,%rcx,%r12,8), %rcx  # &A[i][k]
    movsd   (%rcx), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rcx)
    inc     %rax
    jmp     .div_loop
.div_done:

    # Rank-1 update: for i = k+1 .. n-1, for j = k+1 .. n-1: A[i][j] -= A[i][k] * A[k][j]
    mov     %r12, %rax
    inc     %rax                # i = k+1
.outer_update:
    cmp     %rax, %rbx
    jge     .update_done

    # Load multiplier A[i][k]
    mov     %rax, %rcx
    imul    %r14, %rcx
    lea     (%rsi,%rcx,%r12,8), %rcx
    movsd   (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3   # broadcast multiplier to ymm3

    # Addresses for j = k+1
    # row_k_j = A + k*row_stride + (k+1)*8
    # row_i_j = A + i*row_stride + (k+1)*8
    mov     %r12, %r8
    imul    %r14, %r8
    lea     8(%rsi,%r8,%r12,8), %r8   # &A[k][k+1]
    mov     %rax, %r9
    imul    %r14, %r9
    lea     8(%rsi,%r9,%r12,8), %r9   # &A[i][k+1]

    # Number of columns to update: n - k - 1
    mov     %rbx, %rcx
    sub     %r12, %rcx
    dec     %rcx                # rcx = n - k - 1

    # Vectorized part
    mov     %rcx, %r10
    shr     $2, %r10            # /4
    test    %r10, %r10
    jz      .scalar_update
.vec_update_loop:
    vmovupd (%r8), %ymm0        # load A[k][j..j+3]
    vmovupd (%r9), %ymm1        # load A[i][j..j+3]
    vmulpd  %ymm3, %ymm0, %ymm0 # ymm0 = A[k][j..] * multiplier
    vsubpd  %ymm0, %ymm1, %ymm1 # ymm1 = A[i][j..] - ymm0
    vmovupd %ymm1, (%r9)        # store
    add     $32, %r8
    add     $32, %r9
    dec     %r10
    jnz     .vec_update_loop

.scalar_update:
    mov     %rcx, %r10
    and     $3, %r10            # remainder
    test    %r10, %r10
    jz      .next_i
    mov     %r10, %r11
.scalar_update_loop:
    movsd   (%r8), %xmm0
    movsd   (%r9), %xmm1
    mulsd   %xmm3, %xmm0
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %r11
    jnz     .scalar_update_loop

.next_i:
    inc     %rax
    jmp     .outer_update
.update_done:

    inc     %r12
    jmp     .outer_loop

.zero_pivot:
    # First zero pivot?
    test    %r13, %r13
    jnz     .skip_first_zero
    mov     %r12, %rax
    inc     %rax
    mov     %rax, %r13          # first_zero = k+1 (1-based)
.skip_first_zero:
    inc     %r12
    jmp     .outer_loop

.done:
    mov     %r13, %rax          # return value
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size lu, .-lu
