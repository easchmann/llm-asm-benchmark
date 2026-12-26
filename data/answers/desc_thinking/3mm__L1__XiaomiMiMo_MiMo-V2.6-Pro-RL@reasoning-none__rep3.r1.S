    .text
    .globl mm3
    .type mm3, @function
mm3:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Args before pushes: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E
    # Stack args before pushes: A=8(%rsp), B=16, F=24, C=32, D=40, G=48
    # After 6 pushes (48 bytes): A=56(%rsp), B=64, F=72, C=80, D=88, G=96

    movq %rdi,  %rbx     # rbx = ni
    movq %rsi,  %rbp     # rbp = nj
    movq %rdx,  %r12     # r12 = nk
    movq %rcx,  %r13     # r13 = nl
    movq %r8,   %r14     # r14 = nm
    movq %r9,   %r15     # r15 = E

    # ===== Phase 1: E = A * B (ni x nk times nk x nj -> ni x nj) =====
    # zero E (ni*nj doubles)
    movq %r15, %rdi
    movq %rbx, %rax
    imulq %rbp, %rax
    movq %rax, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.Lz1:
    cmpq $4, %rcx
    jl  .Lz1s
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lz1
.Lz1s:
    testq %rcx, %rcx
    jz .Lz1d
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Lz1s
.Lz1d:

    xorq %r8, %r8            # r8 = i
.L1_i:
    cmpq %rbx, %r8
    jge .L1_iend
    xorq %r9, %r9            # r9 = k
.L1_k:
    cmpq %r12, %r9
    jge .L1_kend

    # Load A[i][k], broadcast to ymm0
    movq %r8, %rax
    imulq %r12, %rax
    addq %r9, %rax
    movq 56(%rsp), %rdx
    vmovsd (%rdx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # rdi = &E[i][0]
    movq %r8, %rdi
    imulq %rbp, %rdi
    leaq (%r15, %rdi, 8), %rdi

    # rsi = &B[k][0]
    movq %r9, %rsi
    imulq %rbp, %rsi
    movq 64(%rsp), %rdx
    leaq (%rdx, %rsi, 8), %rsi

    movq %rbp, %rcx
.L1_j:
    cmpq $4, %rcx
    jl .L1_js
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd (%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rcx
    jmp .L1_j
.L1_js:
    testq %rcx, %rcx
    jz .L1_jd
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd (%rdi), %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jmp .L1_js
.L1_jd:
    incq %r9
    jmp .L1_k
.L1_kend:
    incq %r8
    jmp .L1_i
.L1_iend:

    # ===== Phase 2: F = C * D (nj x nm times nm x nl -> nj x nl) =====
    movq 72(%rsp), %rdi
    movq %rbp, %rax
    imulq %r13, %rax
    movq %rax, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.Lz2:
    cmpq $4, %rcx
    jl .Lz2s
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lz2
.Lz2s:
    testq %rcx, %rcx
    jz .Lz2d
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Lz2s
.Lz2d:

    xorq %r8, %r8
.L2_i:
    cmpq %rbp, %r8
    jge .L2_iend
    xorq %r9, %r9
.L2_k:
    cmpq %r14, %r9
    jge .L2_kend

    movq %r8, %rax
    imulq %r14, %rax
    addq %r9, %rax
    movq 80(%rsp), %rdx
    vmovsd (%rdx, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r8, %rdi
    imulq %r13, %rdi
    movq 72(%rsp), %rdx
    leaq (%rdx, %rdi, 8), %rdi

    movq %r9, %rsi
    imulq %r13, %rsi
    movq 88(%rsp), %rdx
    leaq (%rdx, %rsi, 8), %rsi

    movq %r13, %rcx
.L2_j:
    cmpq $4, %rcx
    jl .L2_js
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd (%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rcx
    jmp .L2_j
.L2_js:
    testq %rcx, %rcx
    jz .L2_jd
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd (%rdi), %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jmp .L2_js
.L2_jd:
    incq %r9
    jmp .L2_k
.L2_kend:
    incq %r8
    jmp .L2_i
.L2_iend:

    # ===== Phase 3: G = E * F (ni x nj times nj x nl -> ni x nl) =====
    movq 96(%rsp), %rdi
    movq %rbx, %rax
    imulq %r13, %rax
    movq %rax, %rcx
    vxorpd %ymm0, %ymm0, %ymm0
.Lz3:
    cmpq $4, %rcx
    jl .Lz3s
    vmovupd %ymm0, (%rdi)
    addq $32, %rdi
    subq $4, %rcx
    jmp .Lz3
.Lz3s:
    testq %rcx, %rcx
    jz .Lz3d
    vmovsd %xmm0, (%rdi)
    addq $8, %rdi
    decq %rcx
    jmp .Lz3s
.Lz3d:

    xorq %r8, %r8
.L3_i:
    cmpq %rbx, %r8
    jge .L3_iend
    xorq %r9, %r9
.L3_k:
    cmpq %rbp, %r9
    jge .L3_kend

    movq %r8, %rax
    imulq %rbp, %rax
    addq %r9, %rax
    vmovsd (%r15, %rax, 8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    movq %r8, %rdi
    imulq %r13, %rdi
    movq 96(%rsp), %rdx
    leaq (%rdx, %rdi, 8), %rdi

    movq %r9, %rsi
    imulq %r13, %rsi
    movq 72(%rsp), %rdx
    leaq (%rdx, %rsi, 8), %rsi

    movq %r13, %rcx
.L3_j:
    cmpq $4, %rcx
    jl .L3_js
    vmovupd (%rsi), %ymm1
    vmulpd %ymm1, %ymm0, %ymm2
    vaddpd (%rdi), %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq $32, %rdi
    addq $32, %rsi
    subq $4, %rcx
    jmp .L3_j
.L3_js:
    testq %rcx, %rcx
    jz .L3_jd
    vmovsd (%rsi), %xmm1
    vmulsd %xmm1, %xmm0, %xmm2
    vaddsd (%rdi), %xmm2, %xmm2
    vmovsd %xmm2, (%rdi)
    addq $8, %rdi
    addq $8, %rsi
    decq %rcx
    jmp .L3_js
.L3_jd:
    incq %r9
    jmp .L3_k
.L3_kend:
    incq %r8
    jmp .L3_i
.L3_iend:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

    .size mm3, .-mm3
