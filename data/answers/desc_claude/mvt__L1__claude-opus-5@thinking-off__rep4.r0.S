    .text
    .globl mvt
    .type mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Single fused pass over A in row-major order:
#   for i: x1[i] += dot(A[i][:], y_1[:])            (reduction along the row)
#          x2[:] += y_2[i] * A[i][:]                (axpy along the row)
# which yields x2[j] = x2[j] + sum_i A[i][j]*y_2[i], the required column sums.

mvt:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r12                  # n
    mov     %r9,  %r13                  # row pointer = A + i*n
    xor     %r14, %r14                  # i = 0
    lea     0(,%r12,8), %r15            # row stride in bytes = n*8

.Lrow_loop:
    vbroadcastsd (%r8,%r14,8), %ymm3    # alpha = y_2[i], broadcast
    vxorpd  %ymm0, %ymm0, %ymm0         # dot accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1         # dot accumulator 1

    xor     %rbx, %rbx                  # j = 0
    mov     %r12, %rax
    and     $-8, %rax                   # n & ~7
    jz      .Ltail8_check

.Lj_loop8:
    vmovupd 0(%r13,%rbx,8), %ymm4       # A[i][j   .. j+3]
    vmovupd 32(%r13,%rbx,8), %ymm5      # A[i][j+4 .. j+7]

    vmovupd 0(%rcx,%rbx,8), %ymm6       # y_1[j   .. j+3]
    vmovupd 32(%rcx,%rbx,8), %ymm7      # y_1[j+4 .. j+7]
    vfmadd231pd %ymm6, %ymm4, %ymm0
    vfmadd231pd %ymm7, %ymm5, %ymm1

    vmovupd 0(%rdx,%rbx,8), %ymm8       # x2[j   .. j+3]
    vmovupd 32(%rdx,%rbx,8), %ymm9      # x2[j+4 .. j+7]
    vfmadd231pd %ymm3, %ymm4, %ymm8
    vfmadd231pd %ymm3, %ymm5, %ymm9
    vmovupd %ymm8, 0(%rdx,%rbx,8)
    vmovupd %ymm9, 32(%rdx,%rbx,8)

    add     $8, %rbx
    cmp     %rax, %rbx
    jb      .Lj_loop8

.Ltail8_check:
    mov     %r12, %rax
    and     $-4, %rax                   # n & ~3
    cmp     %rax, %rbx
    jae     .Ltail4_done

.Lj_loop4:
    vmovupd 0(%r13,%rbx,8), %ymm4
    vmovupd 0(%rcx,%rbx,8), %ymm6
    vfmadd231pd %ymm6, %ymm4, %ymm0
    vmovupd 0(%rdx,%rbx,8), %ymm8
    vfmadd231pd %ymm3, %ymm4, %ymm8
    vmovupd %ymm8, 0(%rdx,%rbx,8)
    add     $4, %rbx
    cmp     %rax, %rbx
    jb      .Lj_loop4

.Ltail4_done:
    # horizontal reduction of ymm0 + ymm1 into xmm0 (scalar)
    vaddpd  %ymm1, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmp     %r12, %rbx
    jae     .Lscalar_done

.Lj_loop1:
    vmovsd  0(%r13,%rbx,8), %xmm4
    vmovsd  0(%rcx,%rbx,8), %xmm6
    vfmadd231sd %xmm6, %xmm4, %xmm0
    vmovsd  0(%rdx,%rbx,8), %xmm8
    vfmadd231sd %xmm3, %xmm4, %xmm8
    vmovsd  %xmm8, 0(%rdx,%rbx,8)
    add     $1, %rbx
    cmp     %r12, %rbx
    jb      .Lj_loop1

.Lscalar_done:
    vaddsd  (%rsi,%r14,8), %xmm0, %xmm0 # x1[i] += dot
    vmovsd  %xmm0, (%rsi,%r14,8)

    add     %r15, %r13                  # next row of A
    add     $1, %r14
    cmp     %r12, %r14
    jb      .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size mvt, .-mvt
    .section .note.GNU-stack,"",@progbits
