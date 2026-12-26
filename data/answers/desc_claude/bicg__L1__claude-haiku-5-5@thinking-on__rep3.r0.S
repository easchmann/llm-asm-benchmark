# void bicg(long m, long n, const double *A, double *s, double *q,
#           const double *p, const double *r)
#
# SysV AMD64 args: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 7th arg r at 8(%rsp)
#
# Register use:
#   rdi = m, rsi = n, rdx = pointer to row i of A, rcx = s, r8 = q, r9 = p
#   r10 = r, r11 = i, rax = j, r12 = m rounded down to even (vector bound)
#   xmm8 = broadcast r[i], xmm9 = running dot product for q[i]

    .text
    .globl bicg
    .type  bicg, @function

bicg:
    mov     8(%rsp), %r10          # r (7th argument), read before any push
    push    %r12

    # s[0..m-1] = 0
    xorpd   %xmm0, %xmm0
    xor     %eax, %eax
zero_loop:
    cmp     %rdi, %rax
    jge     zero_done
    movsd   %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     zero_loop
zero_done:

    mov     %rdi, %r12
    and     $-2, %r12              # vector bound for axpy (m rounded down to even)

    xor     %r11d, %r11d           # i = 0
    mov     %rdx, %rdx             # row pointer starts at A (rdx already = A)

row_loop:
    cmp     %rsi, %r11
    jge     done

    # ri = r[i], broadcast to both lanes of xmm8
    movsd   (%r10,%r11,8), %xmm8
    shufpd  $0, %xmm8, %xmm8

    # q[i] = sum_j row[j] * p[j]   (sequential, same order as the C loop)
    xorpd   %xmm9, %xmm9
    xor     %eax, %eax
dot_loop:
    cmp     %rdi, %rax
    jge     dot_done
    movsd   (%rdx,%rax,8), %xmm0
    mulsd   (%r9,%rax,8), %xmm0
    addsd   %xmm0, %xmm9
    inc     %rax
    jmp     dot_loop
dot_done:
    movsd   %xmm9, (%r8,%r11,8)

    # s[j] += ri * row[j]   (vectorized two elements at a time; elementwise,
    # so results are bit-identical to the scalar form)
    xor     %eax, %eax
axpy_vec:
    cmp     %r12, %rax
    jge     axpy_tail
    movupd  (%rdx,%rax,8), %xmm1
    mulpd   %xmm8, %xmm1
    movupd  (%rcx,%rax,8), %xmm2
    addpd   %xmm1, %xmm2
    movupd  %xmm2, (%rcx,%rax,8)
    add     $2, %rax
    jmp     axpy_vec
axpy_tail:
    cmp     %rdi, %rax
    jge     row_next
    movsd   (%rdx,%rax,8), %xmm1
    mulsd   %xmm8, %xmm1
    movsd   (%rcx,%rax,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rcx,%rax,8)

row_next:
    lea     (%rdx,%rdi,8), %rdx    # advance row pointer by m doubles
    inc     %r11
    jmp     row_loop

done:
    pop     %r12
    ret

    .size  bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
