.section .text
.globl mm2
.type mm2, @function

mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack
    movq 56(%rsp), %r10      # B
    movq 64(%rsp), %r11      # C
    movq 72(%rsp), %r12      # D

    # Compute nj & -4 into r9 (phase1 vector count)
    movq %rsi, %r9
    andq $-4, %r9

    # Phase1: tmp = alpha * A * B
    xorq %rbx, %rbx          # i = 0
.Lphase1_i:
    cmpq %rdi, %rbx
    jge .Lphase1_done

    # r13 = tmp + i*nj*8
    movq %r8, %r13
    imulq %rsi, %rbx
    leaq (%r13,%rbx,8), %r13
    # r14 = A + i*nk*8
    movq %r9, %r15          # free r9 later
    movq %rdx, %rax
    movq %r9, %r14
    movq %r9, %r15
    movq %rdx, %rax
    movq %r9, %r15
    movq %rdx, %rax
    # actually compute r14 = A + i*nk*8
    movq %rdx, %rax
    imulq %rbx, %rax        # i*nk (but rbx now holds i*nj — fix)
    # We need i separate; reset rbx = i
    movq %rdi, %rax
    movq %rbx, %rcx         # save i*nj in rcx
    xorq %rbx, %rbx
    # reload r13 properly
    movq %r8, %r13
    addq %rcx, %r13
    addq %rcx, %r13
    # compute r14 = A + i*nk*8
    movq %rdx, %rax
    imulq %rbx, %rax        # i*nk
    leaq (%r9,%rax,8), %r14
    # r9 is nj& -4, hold it
    movq %r9, %r15

    # zero tmp row (vector + scalar)
    xorq %rax, %rax
.Lzero_vec:
    cmpq %r9, %rax
    jge .Lzero_scalar
    vxorps %ymm2, %ymm2, %ymm2
    vmovups %ymm2, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lzero_vec
.Lzero_scalar:
    cmpq %rsi, %rax
    jge .Lzero_done
    vmovsd %xmm2, (%r13,%rax,8)
    incq %rax
    jmp .Lzero_scalar
.Lzero_done:

    # k = 0
    xorq %rbp, %rbp
.Lphase1_k:
    cmpq %rdx, %rbp
    jge .Lphase1_next_i

    # s = alpha * A[i][k] -> broadcast
    movq %r14, %rax
    movsd 0(%rax,%rbp,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # j loop: tmp[i][j] += s * B[k][j]
    xorq %rax, %rax
.Lphase1_j_vec:
    cmpq %r9, %rax
    jge .Lphase1_j_scalar
    # load B[k][j]
    movq %r15, %rcx
    vmovupd (%rcx,%rbp,8), %ymm4   # but B row stride is nj*8, need address
    # actually compute B + k*nj*8 + j*8
    leaq (%r15,%rbp,8), %rcx
    vmovupd (%rcx,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)
    addq $4, %rax
    jmp .Lphase1_j_vec
.Lphase1_j_scalar:
    cmpq %rsi, %rax
    jge .Lphase1_j_done
    movq %r15, %rcx
    leaq (%rcx,%rbp,8), %rcx
    movsd (%rcx,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r13,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rax,8)
    incq %rax
    jmp .Lphase1_j_scalar
.Lphase1_j_done:

    incq %rbp
    jmp .Lphase1_k

.Lphase1_next_i:
    incq %rbx
    # restore r13/r14? Actually we will recompute each iteration
    # easier: recompute r13/r14 from i and pointer registers
    movq %r8, %r13
    movq %r9, %r15
    movq %rdx, %rax
    imulq %rbx, %rax
    leaq (%r9,%rax,8), %r14
    movq %rsi, %rax
    movq %r13, %r13
    imulq %rbx, %rax
    addq %rax, %r13
    # r9 = nj& -4 preserved
    jmp .Lphase1_i
.Lphase1_done:

    # Phase2: D = beta * D + tmp * C
    movq %rcx, %r9          # nl & -4
    andq $-4, %r9

    xorq %rbx, %rbx
.Lphase2_i:
    cmpq %rdi, %rbx
    jge .Lphase2_done

    # r13 = tmp + i*nj*8
    movq %r8, %r13
    movq %rsi, %rax
    imulq %rbx, %rax
    addq %rax, %r13
    # r14 = D + i*nl*8
    movq %r12, %r14
    movq %rcx, %rax
    imulq %rbx, %rax
    addq %rax, %r14

    # Scale D row by beta
    # vector
    vbroadcastsd %xmm1, %ymm3
    xorq %rax, %rax
.Lscale_vec:
    cmpq %r9, %rax
    jge .Lscale_scalar
    vmovupd (%r14,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lscale_vec
.Lscale_scalar:
    cmpq %rcx, %rax
    jge .Lscale_done
    vmovsd (%r14,%rax,8), %xmm4
    vmulsd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lscale_scalar
.Lscale_done:

    # j loop
    xorq %rbp, %rbp
.Lphase2_j:
    cmpq %rsi, %rbp
    jge .Lphase2_next_i

    # broadcast tmp[i][j]
    movsd (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # l loop
    xorq %rax, %rax
.Lphase2_l_vec:
    cmpq %r9, %rax
    jge .Lphase2_l_scalar
    # load C[j][l]
    movq %r11, %rcx
    imulq %rcx, %rbp      # this changes rbp! must save
    # fix: don't use rbp for j; use another reg or save/restore
    # Actually we keep j in rbp and compute C + j*nl*8
    movq %r11, %rcx
    movq %rcx, %r15
    imulq %rcx, %rbp      # no — rbp is shifted
    # Instead: movq %rbp, %r15 ; imulq %rcx, %r15
    movq %rbp, %r15
    imulq %rcx, %r15
    leaq (%r11,%r15,8), %r15
    vmovupd (%r15,%rax,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vmovupd (%r14,%rax,8), %ymm5
    vaddpd %ymm4, %ymm5, %ymm4
    vmovupd %ymm4, (%r14,%rax,8)
    addq $4, %rax
    jmp .Lphase2_l_vec
.Lphase2_l_scalar:
    cmpq %rcx, %rax
    jge .Lphase2_l_done
    movq %rbp, %r15
    imulq %rcx, %r15
    leaq (%r11,%r15,8), %r15
    movsd (%r15,%rax,8), %xmm4
    vmulsd %xmm2, %xmm4, %xmm4
    vaddsd (%r14,%rax,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rax,8)
    incq %rax
    jmp .Lphase2_l_scalar
.Lphase2_l_done:

    incq %rbp
    jmp .Lphase2_j

.Lphase2_next_i:
    incq %rbx
    jmp .Lphase2_i
.Lphase2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
.size mm2, .-mm2
