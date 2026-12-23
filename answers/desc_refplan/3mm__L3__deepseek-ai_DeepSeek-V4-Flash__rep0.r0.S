.text
.globl mm3

mm3:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp

    movq %rdi, %rdi
    movq %rsi, %rsi
    movq %rdx, %rdx
    movq %rcx, %rcx
    movq %r8, %r8
    movq %r9, %r9

    # Save stack param pointers
    movq 56(%rsp), %rax   # A
    movq %rax, 8(%rsp)
    movq 64(%rsp), %rax   # B
    movq %rax, 16(%rsp)
    movq 72(%rsp), %rax   # F
    movq %rax, 24(%rsp)
    movq 80(%rsp), %rax   # C
    movq %rax, 32(%rsp)
    movq 88(%rsp), %rax   # D
    movq %rax, 40(%rsp)
    movq 96(%rsp), %rax   # G
    movq %rax, 48(%rsp)

    #-----------------------------
    # 1) E = A*B: ni x nj
    # p=ni(ni), r=nk, q=nj
    movq %rdi, %rbx       # i loop
    movq %rdx, %r8        # k count
    movq %rsi, %rcx       # j count

    # clear E: ni*nj doubles
    movq %r9, %rax        # E
    movq %rdi, %r10
    imulq %rsi, %r10
    xorl %ebp, %ebp
.Lclear_E_loop:
    cmpq %r10, %rbp
    jge .Lclear_E_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rbp,8)
    addq $4, %rbp
    jmp .Lclear_E_loop
.Lclear_E_done:

    # matrix multiply loop
    xorl %ebx, %ebx
.Lrow_E:
    cmpq %rdi, %rbx
    jge .Ldone_E

    movq %r9, %r13          # r13 = &E[i][0]
    movq 8(%rsp), %r14      # r14 = A
    imulq %rdx, %rbx
    leaq (%r14,%rbx,8), %r14
    movq %rbx, %rax
    xorl %ebx, %ebx
    movq %rdx, %rdi         # k count now in rdi

    movq 16(%rsp), %r15     # r15 = B start
    movq %r15, %r12

    xorl %eax, %eax         # j=0 (bp)

.Lk_E:
    cmpq %rdi, %rax
    jge .Lnextrow_E

    vbroadcastsd (%r14,%rax,8), %ymm0
    xorl %ebp, %ebp
.Lj_E:
    cmpq %rcx, %rbp
    jge .Lnextk_E

    cmpq $3, %rbp
    jg .Lvec_E

    # scalar tail handling
    vmovsd (%r13,%rbp,8), %xmm1
    vmovsd (%r15,%rbp,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%rbp,8)
    incl %ebp
    jmp .Lj_E

.Lvec_E:
    vmovupd (%r13,%rbp,8), %ymm1
    vmovupd (%r15,%rbp,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rbp,8)
    addq $4, %rbp
    jmp .Lj_E

.Lnextk_E:
    incq %rax
    leaq (%r12,%rcx,8), %r15
    jmp .Lk_E

.Lnextrow_E:
    addq $8, %r13
    incq %rbx
    jmp .Lrow_E
.Ldone_E:

    #-----------------------------
    # 2) F = C*D: nj x nl
    movq 24(%rsp), %r9      # F
    movq %rsi, %rdi         # p=nj
    movq %r8, %rdx          # r=nm
    movq %rcx, %rsi         # q=nl

    # clear F
    movq %r9, %rax
    imulq %rsi, %rdi
    xorl %ebp, %ebp
.Lclear_F_loop:
    cmpq %rdi, %rbp
    jge .Lclear_F_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rbp,8)
    addq $4, %rbp
    jmp .Lclear_F_loop
.Lclear_F_done:

    # reset sizes
    movq 48(%rsp), %rax     # original nj? we have them in saved regs
    movq %rsi, %rcx         # q=nl
    movq %rdx, %r8          # r=nm
    movq %rdi, %rsi         # p=nj

    xorl %ebx, %ebx
.Lrow_F:
    cmpq %rsi, %rbx
    jge .Ldone_F

    movq %r9, %r13          # F row
    movq 32(%rsp), %r14     # C
    imulq %r8, %rbx
    leaq (%r14,%rbx,8), %r14
    movq 40(%rsp), %r15     # D
    movq %r15, %r12

    xorl %eax, %eax

.Lk_F:
    cmpq %r8, %rax
    jge .Lnextrow_F

    vbroadcastsd (%r14,%rax,8), %ymm0
    xorl %ebp, %ebp
.Lj_F:
    cmpq %rcx, %rbp
    jge .Lnextk_F
    cmpq $3, %rbp
    jg .Lvec_F
    vmovsd (%r13,%rbp,8), %xmm1
    vmovsd (%r15,%rbp,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%rbp,8)
    incl %ebp
    jmp .Lj_F

.Lvec_F:
    vmovupd (%r13,%rbp,8), %ymm1
    vmovupd (%r15,%rbp,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rbp,8)
    addq $4, %rbp
    jmp .Lj_F

.Lnextk_F:
    incq %rax
    leaq (%r12,%rcx,8), %r15
    jmp .Lk_F

.Lnextrow_F:
    addq $8, %r13
    incq %rbx
    jmp .Lrow_F
.Ldone_F:

    #-----------------------------
    # 3) G = E*F: ni x nl
    movq 48(%rsp), %r9      # G
    movq %rdi, %rbx         # p = original ni (still in rdi)
    movq %rsi, %rdx         # r = original nj
    movq %rcx, %rsi         # q = original nl

    # clear G
    movq %r9, %rax
    imulq %rsi, %rbx
    xorl %ebp, %ebp
.Lclear_G:
    cmpq %rbx, %rbp
    jge .Lclear_G_done
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rax,%rbp,8)
    addq $4, %rbp
    jmp .Lclear_G
.Lclear_G_done:

    # restore sizes
    movq 48(%rsp), %rax
    movq 8(%rsp), %r14     # E
    movq 24(%rsp), %r15    # F
    movq %rsi, %rcx        # q=nl
    movq %rdx, %r8         # r=nj
    movq %rdi, %rdi        # p=ni

    xorl %ebx, %ebx
.Lrow_G:
    cmpq %rdi, %rbx
    jge .Ldone_G

    movq %r9, %r13         # G row
    imulq %r8, %rbx
    leaq (%r14,%rbx,8), %r14
    movq %r15, %r12

    xorl %eax, %eax
.Lk_G:
    cmpq %r8, %rax
    jge .Lnextrow_G
    vbroadcastsd (%r14,%rax,8), %ymm0
    xorl %ebp, %ebp
.Lj_G:
    cmpq %rcx, %rbp
    jge .Lnextk_G
    cmpq $3, %rbp
    jg .Lvec_G
    vmovsd (%r13,%rbp,8), %xmm1
    vmovsd (%r15,%rbp,8), %xmm2
    vfmadd231sd %xmm0, %xmm2, %xmm1
    vmovsd %xmm1, (%r13,%rbp,8)
    incl %ebp
    jmp .Lj_G
.Lvec_G:
    vmovupd (%r13,%rbp,8), %ymm1
    vmovupd (%r15,%rbp,8), %ymm2
    vfmadd231pd %ymm0, %ymm2, %ymm1
    vmovupd %ymm1, (%r13,%rbp,8)
    addq $4, %rbp
    jmp .Lj_G
.Lnextk_G:
    incq %rax
    leaq (%r12,%rcx,8), %r15
    jmp .Lk_G
.Lnextrow_G:
    addq $8, %r13
    incq %rbx
    jmp .Lrow_G
.Ldone_G:

    vzeroupper
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
