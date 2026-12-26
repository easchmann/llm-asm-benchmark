.section .text
.globl cg

cg:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $64, %rsp

    movq %rdi, %rbx                    # rbx = nx
    movq %rsi, %rbp                    # rbp = ny
    movq %rdx, %r12                    # r12 = nz
    movq %rcx, %r13                    # r13 = iters
    movq %r8, %r14                     # r14 = b
    movq %r9, %r15                     # r15 = x
    movq 64(%rsp), %rax                # work pointer
    movq %rax, 56(%rsp)

    # compute total = nx*ny*nz
    movq %rbx, %rax
    imulq %rbp, %rax
    imulq %r12, %rax
    movq %rax, 48(%rsp)

    # compute strides
    movq %r12, 40(%rsp)                # nz
    movq %rbp, %rax
    imulq %r12, %rax
    movq %rax, 32(%rsp)                # ny*nz
    movq %rax, %rcx
    imulq %rbx, %rcx
    movq %rcx, 24(%rsp)                # nx*ny*nz

    # compute r = b - A*x, store in work[0..N-1]
    movq 56(%rsp), %rdi                # work
    movq 48(%rsp), %rsi                # total
    xorl %eax, %eax
.Lcompute_r:
    movq %rax, %rcx
    xorl %edx, %edx
    divq %r12                          # rax = temp, rdx = k
    movq %rax, 8(%rsp)                 # temp
    movq %rdx, 16(%rsp)                # k
    movq 8(%rsp), %rax
    xorl %edx, %edx
    divq %rbp                          # rax = i, rdx = j
    movq %rax, 0(%rsp)                 # i
    movq %rdx, 4(%rsp)                 # j

    movq %rcx, %rax                    # linear index
    movsd (%r15,%rax,8), %xmm0         # x[linear]

    # 6*x
    movapd %xmm0, %xmm1
    addpd %xmm1, %xmm1                 # 2*x
    movapd %xmm1, %xmm2
    addpd %xmm2, %xmm2                 # 4*x
    addpd %xmm0, %xmm2                 # 5*x
    addpd %xmm0, %xmm2                 # 6*x

    movq 0(%rsp), %rdx                 # i
    testq %rdx, %rdx
    jz .Lskip_im
    movq %rax, %rcx
    subq 24(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_im:
    movq 0(%rsp), %rdx
    incq %rdx
    cmpq %rbx, %rdx
    jge .Lskip_ip
    movq %rax, %rcx
    addq 24(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_ip:
    movq 4(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lskip_jm
    movq %rax, %rcx
    subq 32(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jm:
    movq 4(%rsp), %rdx
    incq %rdx
    cmpq %rbp, %rdx
    jge .Lskip_jp
    movq %rax, %rcx
    addq 32(%rsp), %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jp:
    movq 16(%rsp), %rdx                # k
    testq %rdx, %rdx
    jz .Lskip_km
    movq %rax, %rcx
    decq %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_km:
    movq 16(%rsp), %rdx
    incq %rdx
    cmpq %r12, %rdx
    jge .Lskip_kp
    movq %rax, %rcx
    incq %rcx
    movsd (%r15,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_kp:

    movsd (%r14,%rax,8), %xmm0         # b[linear]
    subsd %xmm2, %xmm0                 # b - A*x
    movsd %xmm0, (%rdi,%rax,8)         # r
    incq %rax
    cmpq %rsi, %rax
    jl .Lcompute_r

    # copy r to p (work[N..2N-1])
    movq 56(%rsp), %rdi
    movq 48(%rsp), %rsi
    xorl %eax, %eax
.Lcopy_rp:
    movsd (%rdi,%rax,8), %xmm0
    movsd %xmm0, (%rdi,%rsi,%rax,8)
    incq %rax
    cmpq %rsi, %rax
    jl .Lcopy_rp

    # initial r.r
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_r0:
    vmovapd (%rdi,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_r0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 8(%rsp)              # rr_old

    cmpq $0, %r13
    je .Ldone

    # main loop
    movq %r13, %rcx
.Lloop:
    # compute Ap = A*p, store in work[2N..3N-1]
    movq 56(%rsp), %rdi
    movq 48(%rsp), %rsi
    xorl %eax, %eax
.Lcompute_ap:
    movq %rax, %rcx
    xorl %edx, %edx
    divq %r12
    movq %rax, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq 8(%rsp), %rax
    xorl %edx, %edx
    divq %rbp
    movq %rax, 0(%rsp)
    movq %rdx, 4(%rsp)

    movq %rcx, %rax                    # linear index
    movq %rsi, %rdx
    addq %rax, %rdx
    movsd (%rdi,%rdx,8), %xmm0

    movapd %xmm0, %xmm1
    addpd %xmm1, %xmm1
    movapd %xmm1, %xmm2
    addpd %xmm2, %xmm2
    addpd %xmm0, %xmm2
    addpd %xmm0, %xmm2

    movq 0(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lskip_im2
    movq %rax, %rcx
    subq 24(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_im2:
    movq 0(%rsp), %rdx
    incq %rdx
    cmpq %rbx, %rdx
    jge .Lskip_ip2
    movq %rax, %rcx
    addq 24(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_ip2:
    movq 4(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lskip_jm2
    movq %rax, %rcx
    subq 32(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jm2:
    movq 4(%rsp), %rdx
    incq %rdx
    cmpq %rbp, %rdx
    jge .Lskip_jp2
    movq %rax, %rcx
    addq 32(%rsp), %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_jp2:
    movq 16(%rsp), %rdx
    testq %rdx, %rdx
    jz .Lskip_km2
    movq %rax, %rcx
    decq %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_km2:
    movq 16(%rsp), %rdx
    incq %rdx
    cmpq %r12, %rdx
    jge .Lskip_kp2
    movq %rax, %rcx
    incq %rcx
    addq %rsi, %rcx
    movsd (%rdi,%rcx,8), %xmm1
    subsd %xmm1, %xmm2
.Lskip_kp2:

    movq %rsi, %rdx
    addq %rsi, %rdx                    # 2N
    addq %rax, %rdx
    movsd %xmm2, (%rdi,%rdx,8)

    incq %rax
    cmpq %rsi, %rax
    jl .Lcompute_ap

    # p·Ap
    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_pAp:
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm1
    movq %rsi, %rdx
    addq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_pAp
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 16(%rsp)             # p_Ap

    vmovsd 8(%rsp), %xmm0
    vdivsd 16(%rsp), %xmm0, %xmm0
    vmovsd %xmm0, 24(%rsp)             # alpha

    vbroadcastsd 24(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_x:
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vaddpd (%r15,%rax,8), %ymm0, %ymm0
    vmovapd %ymm0, (%r15,%rax,8)
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_x

    xorl %eax, %eax
.Lupdate_r:
    movq %rsi, %rdx
    addq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%rdi,%rax,8), %ymm1
    vsubpd %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rdi,%rax,8)
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_r

    vxorpd %ymm0, %ymm0, %ymm0
    xorl %eax, %eax
.Ldot_rnew:
    vmovapd (%rdi,%rax,8), %ymm1
    vfmadd231pd %ymm1, %ymm1, %ymm0
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Ldot_rnew
    vextractf128 $1, %ymm0, %xmm1
    vaddpd %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd %xmm0, 32(%rsp)             # rr_new

    vmovsd 8(%rsp), %xmm0
    vmovsd 32(%rsp), %xmm1
    vdivsd %xmm0, %xmm1, %xmm0
    vmovsd %xmm0, 40(%rsp)             # beta

    vbroadcastsd 40(%rsp), %ymm3
    xorl %eax, %eax
.Lupdate_p:
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd (%rdi,%rdx,8), %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovapd (%rdi,%rax,8), %ymm1
    vaddpd %ymm0, %ymm1, %ymm1
    movq %rsi, %rdx
    addq %rax, %rdx
    vmovapd %ymm1, (%rdi,%rdx,8)
    addq $4, %rax
    cmpq %rsi, %rax
    jl .Lupdate_p

    vmovsd 32(%rsp), %xmm0
    vmovsd %xmm0, 8(%rsp)

    decq %r13
    jnz .Lloop

.Ldone:
    vmovsd 8(%rsp), %xmm0
    addq $64, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.section .note.GNU-stack,"",@progbits
