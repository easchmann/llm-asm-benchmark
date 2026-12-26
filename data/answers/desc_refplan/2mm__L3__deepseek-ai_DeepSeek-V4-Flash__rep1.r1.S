/* mm2.S */
.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load B, C, D from stack
    movq 56(%rsp), %r10   // B
    movq 64(%rsp), %r11   // C
    movq 72(%rsp), %r12   // D

    // Phase 1: tmp = alpha * A * B
    // INPUT: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    xorl %ebx, %ebx              // i = 0
.Lloop_i1:
    cmpq %rdi, %rbx
    jge .Lend_i1

    // Calculate row ptrs
    movq %rsi, %rax             // nj
    imulq $8, %rax
    leaq (%r8,%rbx,%rax), %r13  // tmp row i
    movq %rdx, %rax             // nk
    imulq $8, %rax
    leaq (%r9,%rbx,%rax), %r14  // A row i

    // Zero tmp row (use xmm0 as zero — but it holds alpha, so we must preserve alpha)
    movapd %xmm0, %xmm2         // save alpha
    pxor %xmm0, %xmm0
    movq $0, %rax               // j
.Lzero_tmp_row:
    cmpq %rsi, %rax
    jge .Lend_zero_tmp_row
    movsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_tmp_row
.Lend_zero_tmp_row:
    movapd %xmm2, %xmm0         // restore alpha

    // k loop
    xorl %ebp, %ebp             // k = 0
.Lloop_k1:
    cmpq %rdx, %rbp
    jge .Lend_k1

    // s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm3   // broadcast s

    // B row k
    movq %rbp, %rax
    imulq %rsi, %rax
    leaq (%r10,%rax,8), %r15

    // j vector loop
    xorl %eax, %eax
    movq %rsi, %r9
    andq $-4, %r9               // nj & -4
.Lvector_j1:
    cmpq %r9, %rax
    jge .Lscalar_j1
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lvector_j1

.Lscalar_j1:
    cmpq %rsi, %rax
    jge .Lend_scalar_j1
    movsd (%r13,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lscalar_j1
.Lend_scalar_j1:

    incq %rbp
    jmp .Lloop_k1
.Lend_k1:

    incq %rbx
    jmp .Lloop_i1
.Lend_i1:

    // Phase 2: D = beta*D + tmp*C
    xorl %ebx, %ebx             // i = 0
.Lloop_i2:
    cmpq %rdi, %rbx
    jge .Lend_i2

    // row ptrs
    movq %rcx, %rax             // nl
    imulq $8, %rax
    leaq (%r8,%rbx,%rsi,8), %r13  // tmp row i = tmp + i*nj*8
    leaq (%r12,%rbx,%rax), %r14   // D row i

    // scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9               // nl & -4
.Lvector_scale:
    cmpq %r9, %rax
    jge .Lscalar_scale
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lvector_scale
.Lscalar_scale:
    cmpq %rcx, %rax
    jge .Lend_scalar_scale
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscalar_scale
.Lend_scalar_scale:

    // j loop
    xorl %ebp, %ebp             // j = 0
.Lloop_j2:
    cmpq %rsi, %rbp
    jge .Lend_j2

    // broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm3

    // C row j
    movq %rbp, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r15

    // l vector loop
    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9               // nl & -4
.Lvector_l:
    cmpq %r9, %rax
    jge .Lscalar_l
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lvector_l

.Lscalar_l:
    cmpq %rcx, %rax
    jge .Lend_scalar_l
    movsd (%r14,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscalar_l
.Lend_scalar_l:

    incq %rbp
    jmp .Lloop_j2
.Lend_j2:

    incq %rbx
    jmp .Lloop_i2
.Lend_i2:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
