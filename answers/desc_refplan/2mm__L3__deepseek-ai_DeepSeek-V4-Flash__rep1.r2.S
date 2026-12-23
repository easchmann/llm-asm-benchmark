.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack (after 6 pushes, rsp+48 is original rsp+48 offset)
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Phase 1: tmp = alpha * A * B
    xorl %ebx, %ebx          # i = 0
.Lout_i1:
    cmpq %rdi, %rbx
    jge .Lout_i1_end

    # r13 = tmp + i*nj*8
    movq %rsi, %rax          # nj
    imulq %rbx, %rax         # i*nj
    shlq $3, %rax            # *8
    leaq (%r8,%rax), %r13    # tmp row i

    # r14 = A + i*nk*8
    movq %rdx, %rax          # nk
    imulq %rbx, %rax         # i*nk
    shlq $3, %rax            # *8
    leaq (%r9,%rax), %r14    # A row i

    # Zero tmp row: use scalar loop
    xorl %eax, %eax
    # Preserve alpha in xmm2
    movapd %xmm0, %xmm2
    pxor %xmm0, %xmm0
.Lzero_tmp:
    cmpq %rsi, %rax
    jge .Lzero_tmp_end
    movsd %xmm0, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_tmp
.Lzero_tmp_end:
    movapd %xmm2, %xmm0      # restore alpha

    # k loop
    xorl %ebp, %ebp          # k=0
.Lout_k1:
    cmpq %rdx, %rbp
    jge .Lout_k1_end

    # s = alpha * A[i][k]
    movsd (%r14,%rbp,8), %xmm2
    mulsd %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm3

    # r15 = B + k*nj*8
    movq %rbp, %rax
    imulq %rsi, %rax         # k*nj
    shlq $3, %rax
    leaq (%r10,%rax), %r15   # B row k

    # j vector loop: j=0 to nj&-4
    xorl %eax, %eax
    movq %rsi, %r9
    andq $-4, %r9
.Lvec_j1:
    cmpq %r9, %rax
    jge .Lscal_j1
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lvec_j1
.Lscal_j1:
    cmpq %rsi, %rax
    jge .Lscal_j1_end
    movsd (%r13,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lscal_j1
.Lscal_j1_end:

    incq %rbp
    jmp .Lout_k1
.Lout_k1_end:

    incq %rbx
    jmp .Lout_i1
.Lout_i1_end:

    # Phase 2: D = beta*D + tmp*C
    xorl %ebx, %ebx          # i=0
.Lout_i2:
    cmpq %rdi, %rbx
    jge .Lout_i2_end

    # r13 = tmp + i*nj*8
    movq %rsi, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r8,%rax), %r13

    # r14 = D + i*nl*8
    movq %rcx, %rax
    imulq %rbx, %rax
    shlq $3, %rax
    leaq (%r12,%rax), %r14

    # Scale D row by beta
    vbroadcastsd %xmm1, %ymm3
    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9
.Lvec_scale:
    cmpq %r9, %rax
    jge .Lscal_scale
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lvec_scale
.Lscal_scale:
    cmpq %rcx, %rax
    jge .Lscal_scale_end
    movsd (%r14,%rax,8), %xmm4
    mulsd %xmm1, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscal_scale
.Lscal_scale_end:

    # j loop over tmp row
    xorl %ebp, %ebp          # j=0
.Lout_j2:
    cmpq %rsi, %rbp
    jge .Lout_j2_end

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm3

    # r15 = C + j*nl*8
    movq %rbp, %rax
    imulq %rcx, %rax
    shlq $3, %rax
    leaq (%r11,%rax), %r15

    # l vector loop
    xorl %eax, %eax
    movq %rcx, %r9
    andq $-4, %r9
.Lvec_l:
    cmpq %r9, %rax
    jge .Lscal_l
    vmovupd (%r14,%rax,8), %ymm4
    vmovupd (%r15,%rax,8), %ymm5
    vmulpd %ymm3, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lvec_l
.Lscal_l:
    cmpq %rcx, %rax
    jge .Lscal_l_end
    movsd (%r14,%rax,8), %xmm4
    movsd (%r15,%rax,8), %xmm5
    mulsd %xmm2, %xmm5
    addsd %xmm5, %xmm4
    movsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscal_l
.Lscal_l_end:

    incq %rbp
    jmp .Lout_j2
.Lout_j2_end:

    incq %rbx
    jmp .Lout_i2
.Lout_i2_end:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
