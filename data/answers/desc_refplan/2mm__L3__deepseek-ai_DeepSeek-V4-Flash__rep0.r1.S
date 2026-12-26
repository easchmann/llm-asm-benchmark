.text
.globl mm2
mm2:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load B, C, D from stack offsets
    movq 56(%rsp), %r10   # B
    movq 64(%rsp), %r11   # C
    movq 72(%rsp), %r12   # D

    # Save sizes in callee-saved registers to avoid overwriting
    movq %rdi, %rbx       # ni in rbx
    movq %rsi, %rbp       # nj in rbp
    movq %rdx, %r12       # nk in r12
    movq %rcx, %r13       # nl in r13
    # r8 = tmp, r9 = A, r10 = B, r11 = C, r12 = D (but r12 used for nk now — repurpose)

    # Actually we need D too; free up registers:
    # Use r14 for D, r15 for tmp row
    movq %r12, %r14       # r14 = nk (temporary)
    movq 72(%rsp), %r12   # D in r12 (overwrites old nk)
    movq %r14, %r12       # no, we need nk elsewhere; let's reorganize.

    # Let's redo: we'll keep ni in rbx, nj in rbp, nk in r12, nl in r13, D in r14.
    movq %rdi, %rbx       # ni
    movq %rsi, %rbp       # nj
    movq %rdx, %r12       # nk
    movq %rcx, %r13       # nl
    movq 72(%rsp), %r14   # D
    # r8 = tmp, r9 = A, r10 = B, r11 = C

    # Phase 1: tmp = alpha * A * B
    xorq %r15, %r15       # i = 0

.Lp1_i:
    cmpq %rbx, %r15
    jge .Lp1_done

    # r13 = tmp + i*nj*8  (but r13 holds nl now — use another register)
    movq %r8, %rax
    movq %r15, %rcx
    imulq %rbp, %rcx      # i*nj
    leaq (%rax,%rcx,8), %rsi     # tmp row in rsi (free to use)

    # rdi = A + i*nk*8
    movq %r9, %rax
    movq %r15, %rcx
    imulq %r12, %rcx      # i*nk
    leaq (%rax,%rcx,8), %rdi     # A row in rdi

    # Zero tmp row: vector part
    xorq %rax, %rax
    movq %rbp, %rcx
    andq $-4, %rcx
    vxorps %ymm0, %ymm0, %ymm0
.Lp1_zero_vec:
    cmpq $0, %rcx
    je .Lp1_zero_scalar
    vmovupd %ymm0, (%rsi,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq %rbp, %rax
    jge .Lp1_zero_done
    vmovsd %xmm0, (%rsi,%rax,8)
    incq %rax
    jmp .Lp1_zero_scalar
.Lp1_zero_done:

    # k loop
    xorq %rcx, %rcx       # k = 0
.Lp1_k:
    cmpq %r12, %rcx
    jge .Lp1_k_done

    # s = alpha * A[i][k]
    vmovsd (%rdi,%rcx,8), %xmm2
    vmulpd %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # r15 = B + k*nj*8  (use rdx temporarily but rdx not needed now)
    movq %rcx, %rdx
    imulq %rbp, %rdx
    leaq (%r10,%rdx,8), %rdx     # B row

    # j loop vector part
    xorq %rax, %rax
    movq %rbp, %rsi_tmp          # can't use rsi directly? we'll use rsi as counter
    movq %rbp, %r11              # save nj? no, use another
    # Let's just use rax as j, r11 as counter
    movq %rbp, %r11
    andq $-4, %r11
.Lp1_j_vec:
    cmpq $0, %r11
    je .Lp1_j_scalar
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%rsi,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rsi,%rax,8)
    addq $4, %rax
    subq $4, %r11
    jmp .Lp1_j_vec
.Lp1_j_scalar:
    cmpq %rbp, %rax
    jge .Lp1_j_done
    vmovsd (%rdx,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vmovsd (%rsi,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rsi,%rax,8)
    incq %rax
    jmp .Lp1_j_scalar
.Lp1_j_done:

    incq %rcx
    addq $8, %rdi          # A row next element
    jmp .Lp1_k
.Lp1_k_done:

    incq %r15
    jmp .Lp1_i
.Lp1_done:

    # Phase 2: D = beta*D + tmp*C
    vbroadcastsd %xmm1, %ymm3

    xorq %r15, %r15       # i = 0
.Lp2_i:
    cmpq %rbx, %r15
    jge .Lp2_done

    # rsi = tmp row
    movq %r8, %rax
    movq %r15, %rcx
    imulq %rbp, %rcx
    leaq (%rax,%rcx,8), %rsi

    # rdi = D row
    movq %r14, %rax
    movq %r15, %rcx
    imulq %r13, %rcx
    leaq (%rax,%rcx,8), %rdi

    # Scale D row by beta
    xorq %rax, %rax
    movq %r13, %rcx
    andq $-4, %rcx
.Lp2_scale_vec:
    cmpq $0, %rcx
    je .Lp2_scale_scalar
    vmovupd (%rdi,%rax,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rax,8)
    addq $4, %rax
    subq $4, %rcx
    jmp .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq %r13, %rax
    jge .Lp2_scale_done
    vmovsd (%rdi,%rax,8), %xmm4
    vmulpd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%rdi,%rax,8)
    incq %rax
    jmp .Lp2_scale_scalar
.Lp2_scale_done:

    # j loop
    xorq %rcx, %rcx       # j = 0
.Lp2_j:
    cmpq %rbp, %rcx
    jge .Lp2_j_done

    # load tmp[i][j] broadcast
    vmovsd (%rsi,%rcx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # rdx = C + j*nl*8
    movq %rcx, %rdx
    imulq %r13, %rdx
    leaq (%r11,%rdx,8), %rdx

    # l loop vector part
    xorq %rax, %rax
    movq %r13, %r8
    andq $-4, %r8
.Lp2_l_vec:
    cmpq $0, %r8
    je .Lp2_l_scalar
    vmovupd (%rdx,%rax,8), %ymm4
    vmovupd (%rdi,%rax,8), %ymm5
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi,%rax,8)
    addq $4, %rax
    subq $4, %r8
    jmp .Lp2_l_vec
.Lp2_l_scalar:
    cmpq %r13, %rax
    jge .Lp2_l_done
    vmovsd (%rdx,%rax,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vmovsd (%rdi,%rax,8), %xmm5
    vaddpd %xmm4, %xmm5, %xmm5
    vmovsd %xmm5, (%rdi,%rax,8)
    incq %rax
    jmp .Lp2_l_scalar
.Lp2_l_done:

    incq %rcx
    jmp .Lp2_j
.Lp2_j_done:

    incq %r15
    jmp .Lp2_i
.Lp2_done:

    vzeroupper
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
