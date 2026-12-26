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
    mov     %rsi, %rbp          # A (base address, callee-saved)
    mov     %rdx, %r15          # ipiv
    xor     %r13, %r13          # first_zero = 0 (0 means none yet)
    mov     %rbx, %r14
    shl     $3, %r14            # r14 = row_stride = n * 8 (bytes)
    xor     %r12, %r12          # k = 0

.outer_loop:
    cmp     %r12, %rbx
    jge     .done

    # Precompute column offset = k * 8
    mov     %r12, %r10
    shl     $3, %r10            # r10 = k * 8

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
    add     %r10, %rcx          # + k*8
    add     %rbp, %rcx          # + A
    movsd   (%rcx), %xmm1       # load A[i][k]
    andpd   abs_mask(%rip), %xmm1  # absolute value
    ucomisd %xmm0, %xmm1        # compare max_val (xmm0) with |A[i][k]| (xmm1)
    jb      .update_max         # if max_val < |A[i][k]| (CF=1), update
    jmp     .pivot_next
.update_max:
    movsd   %xmm1, %xmm0        # max_val = |A[i][k]|
    mov     %rax, %rdx          # max_idx = i
.pivot_next:
    inc     %rax
    jmp     .pivot_loop

.pivot_done:
    # Store ipiv[k] = max_idx (0-based)
    mov     %rdx, (%r15,%r12,8)

    # Check if max_val is zero
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    je      .zero_pivot

    # Non-zero pivot: swap rows k and max_idx if different
    cmp     %rdx, %r12
    je      .no_swap

    # Compute row_k = A + k*row_stride
    mov     %r12, %rax
    imul    %r14, %rax
    add     %rbp, %rax          # rax = row_k
    # Compute row_p = A + max_idx*row_stride
    mov     %rdx, %rcx
    imul    %r14, %rcx
    add     %rbp, %rcx          # rcx = row_p

    # Vectorized swap (4 doubles per iteration)
    mov     %rbx, %r8
    shr     $2, %r8             # n/4
    test    %r8, %r8
    jz      .swap_remainder
.swap_vec_loop:
    vmovupd (%rax), %ymm0
    vmovupd (%rcx), %ymm1
    vmovupd %ymm1, (%rax)
    vmovupd %ymm0, (%rcx)
    add     $32, %rax
    add     $32, %rcx
    dec     %r8
    jnz     .swap_vec_loop

.swap_remainder:
    mov     %rbx, %r8
    and     $3, %r8             # n % 4
    test    %r8, %r8
    jz      .no_swap
    mov     %r8, %r9
.swap_scalar_loop:
    movsd   (%rax), %xmm0
    movsd   (%rcx), %xmm1
    movsd   %xmm1, (%rax)
    movsd   %xmm0, (%rcx)
    add     $8, %rax
    add     $8, %rcx
    dec     %r9
    jnz     .swap_scalar_loop

.no_swap:
    # Load pivot value A[k][k] (now at row_k + k*8)
    mov     %r12, %rax
    imul    %r14, %rax
    add     %rbp, %rax          # rax = row_k
    add     %r10, %rax          # rax = &A[k][k]
    movsd   (%rax), %xmm2       # pivot

    # Compute multipliers: A[i][k] /= pivot for i = k+1 .. n-1
    mov     %r12, %rax
    inc     %rax                # i = k+1
.div_loop:
    cmp     %rax, %rbx
    jge     .div_done
    mov     %rax, %rcx
    imul    %r14, %rcx
    add     %r10, %rcx          # + k*8
    add     %rbp, %rcx          # + A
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
    add     %r10, %rcx          # + k*8
    add     %rbp, %rcx          # + A
    movsd   (%rcx), %xmm3
    vbroadcastsd %xmm3, %ymm3   # broadcast multiplier to ymm3

    # Addresses for j = k+1
    # row_k_j = A + k*row_stride + (k+1)*8
    # row_i_j = A + i*row_stride + (k+1)*8
    mov     %r12, %r8
    imul    %r14, %r8
    add     %rbp, %r8           # r8 = A + k*row_stride
    add     $8, %r8             # r8 = &A[k][k+1]  (since %r10 = k*8, (k+1)*8 = k*8+8)
    mov     %rax, %r9
    imul    %r14, %r9
    add     %rbp, %r9           # r9 = A + i*row_stride
    add     $8, %r9             # r9 = &A[i][k+1]

    # Number of columns to update: n - k - 1
    mov     %rbx, %rcx
    sub     %r12, %rcx
    dec     %rcx                # rcx = n - k - 1
    test    %rcx, %rcx
    jle     .next_i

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
