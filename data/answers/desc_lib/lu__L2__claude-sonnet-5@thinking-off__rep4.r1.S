    .text
    .globl lu
    .type lu, @function

lu:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    # rdi=n, rsi=A, rdx=ipiv
    mov     %rdi, %r9        # r9 = n
    mov     %rsi, %r10       # r10 = A base
    mov     %rdx, %r11       # r11 = ipiv base

    xor     %r8, %r8         # r8 = k = 0
    xor     %rbp, %rbp       # rbp = return value accumulator (0 = not set)

    test    %r9, %r9
    jle     .Ldone

.Lk_loop:
    cmp     %r8, %r9
    jge     .Ldone

    # ----- find pivot row: max |A[i*n+k]| for i in [k, n-1] -----
    mov     %r8, %r12        # r12 = best_i = k

    mov     %r8, %rax
    imul    %r9, %rax        # rax = k*n
    add     %r8, %rax        # rax = k*n + k
    lea     (%r10,%rax,8), %r13   # r13 = &A[k*n+k]  (fixed pivot column address for this k)

    movsd   (%r13), %xmm0
    andpd   .Labsmask(%rip), %xmm0   # xmm0 = best_val

    mov     %r8, %r14        # r14 = i
    mov     %r13, %r15       # r15 = &A[i*n+k], starts at pivot address

.Lpivot_search:
    inc     %r14
    cmp     %r14, %r9
    jge     .Lpivot_done
    add     %r9, %r15        # move down one row, same column
    movsd   (%r15), %xmm1
    andpd   .Labsmask(%rip), %xmm1
    ucomisd %xmm0, %xmm1
    jbe     .Lpivot_search
    movapd  %xmm1, %xmm0
    mov     %r14, %r12
    jmp     .Lpivot_search

.Lpivot_done:
    mov     %r12, (%r11,%r8,8)   # ipiv[k] = best_i

    # ----- swap rows k and best_i if different -----
    cmp     %r8, %r12
    je      .Lno_swap

    mov     %r8, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %rcx   # rcx = &A[k*n]

    mov     %r12, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %rdx   # rdx = &A[best_i*n]

    xor     %rax, %rax
.Lswap_loop:
    cmp     %rax, %r9
    jle     .Lno_swap
    movsd   (%rcx,%rax,8), %xmm0
    movsd   (%rdx,%rax,8), %xmm1
    movsd   %xmm1, (%rcx,%rax,8)
    movsd   %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     .Lswap_loop

.Lno_swap:
    # ----- check pivot value (A[k*n+k], after possible swap) -----
    movsd   (%r13), %xmm0
    xorpd   %xmm1, %xmm1
    ucomisd %xmm1, %xmm0
    jp      .Lpivot_nonzero   # NaN guard, treat as nonzero (shouldn't occur)
    je      .Lpivot_zero
    jmp     .Lpivot_nonzero

.Lpivot_zero:
    test    %rbp, %rbp
    jnz     .Lnext_k
    lea     1(%r8), %rbp
    jmp     .Lnext_k

.Lpivot_nonzero:
    # ----- elimination -----
    mov     %r8, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %r14   # r14 = &A[k*n]  (pivot row base)

    mov     %r8, %rbx
    inc     %rbx              # i = k+1
.Lelim_row_loop:
    cmp     %rbx, %r9
    jge     .Lnext_k

    mov     %rbx, %rax
    imul    %r9, %rax
    lea     (%r10,%rax,8), %r15   # r15 = &A[i*n]

    movsd   (%r15,%r8,8), %xmm1    # A[i*n+k]
    movsd   (%r13), %xmm2          # pivot value
    divsd   %xmm2, %xmm1
    movsd   %xmm1, (%r15,%r8,8)    # store factor

    mov     %r8, %rcx
    inc     %rcx               # j = k+1
.Lelim_col_loop:
    cmp     %rcx, %r9
    jge     .Lelim_row_next

    movsd   (%r14,%rcx,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   (%r15,%rcx,8), %xmm4
    subsd   %xmm3, %xmm4
    movsd   %xmm4, (%r15,%rcx,8)

    inc     %rcx
    jmp     .Lelim_col_loop

.Lelim_row_next:
    inc     %rbx
    jmp     .Lelim_row_loop

.Lnext_k:
    inc     %r8
    jmp     .Lk_loop

.Ldone:
    mov     %rbp, %rax

    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size lu, .-lu

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff
