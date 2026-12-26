.section .rodata
.align 32
abs_mask: .quad 0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
zero:     .double 0.0
one:      .double 1.0

.section .text
.globl lu
.type lu, @function
lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $16, %rsp                 # keep stack aligned, space for first_zero
    mov     $0, (%rsp)                # first_zero = 0

    mov     %rdi, %r12                # n
    mov     %rsi, %r13                # A
    mov     %rdx, %r14                # ipiv
    xor     %r15, %r15                # k = 0

.L_outer_loop:
    cmp     %r15, %r12
    jge     .L_done

    # ---------- pivot search for column k ----------
    mov     %r15, %rbx                # p = k
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax                # rax = k*n + k
    movsd   (%r13,%rax,8), %xmm0
    andpd   abs_mask(%rip), %xmm0     # |A[k][k]|

    mov     %r15, %rsi
    inc     %rsi                      # i = k+1
.L_pivot_loop:
    cmp     %rsi, %r12
    jge     .L_pivot_done
    mov     %rsi, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm1
    andpd   abs_mask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    ja      .L_new_max
    jmp     .L_pivot_next
.L_new_max:
    mov     %rsi, %rbx
    movsd   %xmm1, %xmm0
.L_pivot_next:
    inc     %rsi
    jmp     .L_pivot_loop
.L_pivot_done:

    # store ipiv[k] = p
    mov     %rbx, (%r14,%r15,8)

    # check if pivot is zero
    ucomisd zero(%rip), %xmm0
    je      .L_pivot_zero

    # ---------- swap rows k and p if needed ----------
    cmp     %rbx, %r15
    je      .L_no_swap
    xor     %rsi, %rsi                # j = 0
.L_swap_vec:
    mov     %r12, %rax
    sub     %rsi, %rax
    cmp     $4, %rax
    jl      .L_swap_scalar
    mov     %r15, %rax
    imul    %r12, %rax
    add     %rsi, %rax
    lea     (%r13,%rax,8), %rdi       # row k + j
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rsi, %rax
    lea     (%r13,%rax,8), %rdx       # row p + j
    vmovupd (%rdi), %ymm0
    vmovupd (%rdx), %ymm1
    vmovupd %ymm1, (%rdi)
    vmovupd %ymm0, (%rdx)
    add     $4, %rsi
    jmp     .L_swap_vec
.L_swap_scalar:
    cmp     %rsi, %r12
    jge     .L_no_swap
    mov     %r15, %rax
    imul    %r12, %rax
    add     %rsi, %rax
    lea     (%r13,%rax,8), %rdi
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %rsi, %rax
    lea     (%r13,%rax,8), %rdx
    movsd   (%rdi), %xmm0
    movsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdi)
    movsd   %xmm0, (%rdx)
    inc     %rsi
    jmp     .L_swap_scalar
.L_no_swap:

    # ---------- compute reciprocal of pivot ----------
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm1      # pivot
    movsd   one(%rip), %xmm0
    divsd   %xmm1, %xmm0              # xmm0 = 1/pivot

    # ---------- update column k (multipliers) ----------
    mov     %r15, %rsi
    inc     %rsi
.L_col_update:
    cmp     %rsi, %r12
    jge     .L_col_done
    mov     %rsi, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%r13,%rax,8)
    inc     %rsi
    jmp     .L_col_update
.L_col_done:

    # ---------- rank-1 update of trailing submatrix ----------
    mov     %r15, %rax
    inc     %rax                      # rax = k+1
    cmp     %rax, %r12
    jge     .L_rank1_done             # no trailing submatrix

    # row_k_base = A + (k*n + k+1)*8
    mov     %r15, %rax
    imul    %r12, %rax
    add     %r15, %rax
    inc     %rax
    lea     (%r13,%rax,8), %r11       # r11 = row_k_base (constant for this k)
    # remaining columns = n - (k+1)
    mov     %r12, %r10
    sub     %r15, %r10
    dec     %r10                      # r10 = n - k - 1

    mov     %r15, %rsi
    inc     %rsi                      # i = k+1
.L_row_loop:
    cmp     %rsi, %r12
    jge     .L_rank1_done
    # multiplier = A[i][k]
    mov     %rsi, %rax
    imul    %r12, %rax
    add     %r15, %rax
    movsd   (%r13,%rax,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # row_i_ptr = A + (i*n + k+1)*8
    mov     %rsi, %rax
    imul    %r12, %rax
    add     %r15, %rax
    inc     %rax
    lea     (%r13,%rax,8), %r9

    mov     %r11, %r8                 # row_k_ptr
    mov     %r10, %rcx                # remaining columns for this row
    test    %rcx, %rcx
    jz      .L_row_done

.L_vec_loop:
    cmp     $4, %rcx
    jl      .L_scalar_loop
    vmovupd (%r8), %ymm0              # row k segment
    vmovupd (%r9), %ymm1              # row i segment
    vmulpd  %ymm2, %ymm0, %ymm3       # multiplier * row_k
    vsubpd  %ymm3, %ymm1, %ymm1       # row_i - multiplier*row_k
    vmovupd %ymm1, (%r9)
    add     $32, %r8
    add     $32, %r9
    sub     $4, %rcx
    jmp     .L_vec_loop

.L_scalar_loop:
    test    %rcx, %rcx
    jz      .L_row_done
    movsd   (%r8), %xmm0
    mulsd   %xmm2, %xmm0
    movsd   (%r9), %xmm1
    subsd   %xmm0, %xmm1
    movsd   %xmm1, (%r9)
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jmp     .L_scalar_loop

.L_row_done:
    inc     %rsi
    jmp     .L_row_loop

.L_rank1_done:
    inc     %r15
    jmp     .L_outer_loop

.L_pivot_zero:
    # record first zero pivot
    mov     (%rsp), %rdx
    test    %rdx, %rdx
    jnz     .L_zero_cont
    lea     1(%r15), %rdx
    mov     %rdx, (%rsp)
.L_zero_cont:
    inc     %r15
    jmp     .L_outer_loop

.L_done:
    mov     (%rsp), %rax              # return value
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size lu, .-lu
