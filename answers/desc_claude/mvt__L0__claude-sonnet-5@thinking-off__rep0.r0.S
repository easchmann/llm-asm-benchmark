.text
.globl mvt
.type mvt,@function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15      # n
    movq    %rsi, %r12      # x1
    movq    %rdx, %r13      # x2
    movq    %rcx, %r14      # y_1
    movq    %r8,  %rbx      # y_2
    movq    %r9,  %r10      # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %rax, %rax      # i = 0
.Lrow_loop1:
    cmpq    %r15, %rax
    jge     .Lrow_loop1_done

    movq    %rax, %r8       # i
    imulq   %r15, %r8       # i*n
    leaq    (%r10,%r8,8), %r9   # pointer to A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0
    movq    %r15, %r11
    andq    $-4, %r11       # n rounded down to multiple of 4

.Lcol_loop1_vec:
    cmpq    %r11, %rcx
    jge     .Lcol_loop1_tail
    vmovupd (%r9,%rcx,8), %ymm1
    vmovupd (%r14,%rcx,8), %ymm2
    vfmadd231pd %ymm2, %ymm1, %ymm0
    addq    $4, %rcx
    jmp     .Lcol_loop1_vec

.Lcol_loop1_tail:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Lcol_loop1_scalar:
    cmpq    %r15, %rcx
    jge     .Lcol_loop1_done
    vmovsd  (%r9,%rcx,8), %xmm1
    vmovsd  (%r14,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lcol_loop1_scalar

.Lcol_loop1_done:
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r12,%rax,8)

    incq    %rax
    jmp     .Lrow_loop1

.Lrow_loop1_done:

    # ---------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    xorq    %rax, %rax      # i = 0
.Lrow_loop2:
    cmpq    %r15, %rax
    jge     .Lrow_loop2_done

    vxorsd  %xmm0, %xmm0, %xmm0
    xorq    %rcx, %rcx      # j = 0

.Lcol_loop2:
    cmpq    %r15, %rcx
    jge     .Lcol_loop2_done
    movq    %rcx, %r8
    imulq   %r15, %r8       # j*n
    addq    %rax, %r8       # j*n + i
    vmovsd  (%r10,%r8,8), %xmm1
    vmovsd  (%rbx,%rcx,8), %xmm2
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lcol_loop2

.Lcol_loop2_done:
    vmovsd  (%r13,%rax,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r13,%rax,8)

    incq    %rax
    jmp     .Lrow_loop2

.Lrow_loop2_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Ldone:
    ret

.size mvt,.-mvt
