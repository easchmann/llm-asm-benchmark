.text
.globl bicg
.type bicg, @function

# void bicg(long m, long n, const double *A, double *s,
#           double *q, const double *p, const double *r)
# SysV: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r

bicg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rdi, %r12          # m
    movq %rsi, %r13          # n
    movq %rdx, %r14          # A
    movq %rcx, %rbx          # s
    movq %r8, %r15           # q
    movq %r9, %rbp           # p
    movq 56(%rsp), %r10      # r  (after 6 pushes)

    # ------------------------------------------------------------
    # Initialize s[0..m-1] = 0
    # ------------------------------------------------------------
    xorl %eax, %eax
.Linit_loop:
    cmpq %r12, %rax
    jge .Linit_done

    movq %r12, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jb .Linit_scalar

    vxorps %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx,%rax,8)
    addq $4, %rax
    jmp .Linit_loop

.Linit_scalar:
    vxorps %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, (%rbx,%rax,8)
    incq %rax
    jmp .Linit_loop

.Linit_done:

    # ------------------------------------------------------------
    # Main loops: for i = 0..n-1
    # ------------------------------------------------------------
    xorl %ecx, %ecx          # i = 0
.Louter_loop:
    cmpq %r13, %rcx
    jge .Ldone

    # row_ptr = A + i*m
    movq %rcx, %rax
    imulq %r12, %rax
    leaq (%r14,%rax,8), %rdi

    # q_acc = 0 (ymm0), q_scalar = 0 (xmm5)
    vxorps %ymm0, %ymm0, %ymm0
    vxorps %xmm5, %xmm5, %xmm5

    # broadcast r[i]
    movsd (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1

    # inner loop over j
    xorl %eax, %eax          # j = 0
.Linner_loop:
    cmpq %r12, %rax
    jge .Linner_done

    movq %r12, %rdx
    subq %rax, %rdx
    cmpq $4, %rdx
    jb .Linner_scalar

    # Vector part: process 4 doubles
    vmovupd (%rdi,%rax,8), %ymm2    # A[j..j+3]
    vmovupd (%rbp,%rax,8), %ymm3    # p[j..j+3]
    vmovupd (%rbx,%rax,8), %ymm4    # s[j..j+3]

    # s[j..j+3] += r_i * A[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm4
    # q_acc += A[j..j+3] * p[j..j+3]
    vfmadd231pd %ymm2, %ymm3, %ymm0

    vmovupd %ymm4, (%rbx,%rax,8)    # store s back

    addq $4, %rax
    jmp .Linner_loop

    # Scalar tail (1-3 elements)
.Linner_scalar:
.Lscalar_loop:
    cmpq %r12, %rax
    jge .Lscalar_done

    movsd (%rdi,%rax,8), %xmm2    # A[j]
    movsd (%rbp,%rax,8), %xmm3    # p[j]
    movsd (%rbx,%rax,8), %xmm4    # s[j]

    # s[j] += r_i * A[j]
    vfmadd231sd %xmm1, %xmm2, %xmm4
    movsd %xmm4, (%rbx,%rax,8)

    # q_scalar += A[j] * p[j]
    vfmadd231sd %xmm2, %xmm3, %xmm5

    incq %rax
    jmp .Lscalar_loop

.Lscalar_done:
    jmp .Linner_done

.Linner_done:
    # Horizontal sum of q_acc (ymm0) plus scalar tail (xmm5)
    vextractf128 $1, %ymm0, %xmm6
    vaddpd %xmm0, %xmm6, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd %xmm5, %xmm0, %xmm0

    # q[i] = result
    vmovsd %xmm0, (%r15,%rcx,8)

    incq %rcx                 # i++
    jmp .Louter_loop

.Ldone:
    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size bicg, .-bicg
