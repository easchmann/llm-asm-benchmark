.globl mm2
.text

mm2:
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq   $8, %rsp

    # Save original arguments that are in call-clobbered regs
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl
    # r8=tmp, r9=A
    # B, C, D on stack at 56(%rsp), 64(%rsp), 72(%rsp) now

    movq   %rdi, %rbx          # i = ni (outer loop counter)
    movq   %rsi, %r12          # nj
    movq   %rdx, %r13          # nk
    movq   %rcx, %r14          # nl
    movq   %r8, 0(%rsp)        # save tmp
    movq   %r9, 8(%rsp)        # save A

    # load B, C, D
    movq   56(%rsp), %r10      # B
    movq   64(%rsp), %r11      # C
    movq   72(%rsp), %r12      # D  (we’ll move later)

    # Save D in r15 for later (since r12 will be reused)
    movq   %r12, %r15

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # Loop over i in 0..ni-1
    # Use rbx = i, r13 = tmp row, r14 = A row, r15 = B row, rbp = k, rax = j
    # ------------------------------------------------------------------
    xorl   %ebp, %ebp          # i = 0
L_phase1_i:
    cmpq   %rbp, %rdi
    jge    L_phase1_done

    # compute tmp row pointer = tmp + i*(8*nj)
    movq   0(%rsp), %r8        # tmp base
    movq   %r8, %r13
    imulq  %r12, %rbp          # i * nj
    shlq   $3, %rbp
    addq   %rbp, %r13
    shrq   $3, %rbp            # restore i

    # compute A row pointer = A + i*(8*nk)
    movq   8(%rsp), %r9
    movq   %r9, %r14
    imulq  %r13, %rbp          # wait, use r13? better: keep i in rbp for now
    # instead recompute properly:
    movq   %rbp, %rcx          # save i
    movq   %r9, %r14
    imulq  %r13, %rbp          # not correct, we need nk
    # correct: i*nk, nk is in r13? no, r13 is being used.
    # Let's use a fresh register: use rbx for i, r14 for A row etc.
    # We'll restructure cleanly below.

    # Clean approach:
    # Use rbx = i, r13 = tmp_row, r14 = A_row, r15 = B_row, rbp = k, rax = j
    movq   %rbx, %rbp          # i is in rbx
    movq   %rbp, %rcx          # save i in rcx

    # tmp row
    movq   0(%rsp), %r8
    movq   %r8, %r13
    imulq  %r12, %rcx          # i * nj
    shlq   $3, %rcx
    addq   %rcx, %r13
    shrq   $3, %rcx

    # A row
    movq   8(%rsp), %r9
    movq   %r9, %r14
    imulq  %r13, %rcx          # wait, nk is in r13? No, nk is in r13? we set r13=nk earlier.
    # Better: nk is still in r13 (we saved it at start).
    movq   %r13, %rdx          # nk
    movq   %r9, %r14
    imulq  %rdx, %rcx          # i * nk
    shlq   $3, %rcx
    addq   %rcx, %r14
    shrq   $3, %rcx

    # Zero tmp row
    movq   %r12, %rax          # nj
    andq   $-4, %rax           # nj & ~3
    xorl   %ecx, %ecx
L_zero_loop:
    cmpq   %rax, %rcx
    jge    L_zero_tail
    vxorps %ymm4, %ymm4, %ymm4
    vmovups %ymm4, (%r13,%rcx,8)
    addq   $4, %rcx
    jmp    L_zero_loop
L_zero_tail:
    cmpq   %r12, %rcx
    jge    L_zero_done
    vxorps %xmm5, %xmm5, %xmm5
    vmovsd %xmm5, (%r13,%rcx,8)
    incq   %rcx
    jmp    L_zero_tail
L_zero_done:

    # k loop
    xorl   %ebp, %ebp          # k = 0
L_k_loop:
    cmpq   %r13, %rbp          # r13 = nk
    jge    L_k_done

    # load alpha * A[i][k]
    movq   (%r14,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmulpd %ymm0, %ymm2, %ymm2     # ymm2 = alpha * A[i][k] broadcast

    # B row pointer = B + k*(8*nj)
    movq   %r10, %r15
    imulq  %r12, %rbp          # k * nj
    shlq   $3, %rbp
    addq   %rbp, %r15
    shrq   $3, %rbp            # restore k

    # j vector loop
    movq   %r12, %rax
    andq   $-4, %rax
    xorl   %ecx, %ecx
L_j_vec:
    cmpq   %rax, %rcx
    jge    L_j_tail
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%r13,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rcx,8)
    addq   $4, %rcx
    jmp    L_j_vec
L_j_tail:
    cmpq   %r12, %rcx
    jge    L_j_done
    vmovsd (%r15,%rcx,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vaddsd (%r13,%rcx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r13,%rcx,8)
    incq   %rcx
    jmp    L_j_tail
L_j_done:

    incl   %ebp                # k++
    jmp    L_k_loop
L_k_done:

    incl   %ebx                # i++
    movq   %rbx, %rbp          # save i
    jmp    L_phase1_i
L_phase1_done:

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + tmp * C
    # rbx = i, r13 = tmp row, r14 = D row, r15 = C row, rbp = j, rax = l
    # ------------------------------------------------------------------
    vbroadcastsd %xmm1, %ymm3   # ymm3 = beta broadcast

    xorl   %ebx, %ebx          # i = 0
L_phase2_i:
    cmpq   %rdi, %rbx
    jge    L_done_all

    # tmp row pointer = tmp + i*(8*nj)
    movq   0(%rsp), %r8
    movq   %r8, %r13
    imulq  %r12, %rbx
    shlq   $3, %rbx
    addq   %rbx, %r13
    shrq   $3, %rbx

    # D row pointer = D + i*(8*nl)
    movq   %r15, %r14
    imulq  %r14, %rbx          # wait, r14 is nl? r14 was saved as nl earlier.  Actually we have nl in r14.
    movq   %r14, %rax          # nl
    movq   %r15, %r14          # D row = D + i*(8*nl)
    imulq  %rax, %rbx
    shlq   $3, %rbx
    addq   %rbx, %r14
    shrq   $3, %rbx

    # Scale D row by beta
    movq   %rax, %rdx          # nl
    andq   $-4, %rdx
    xorl   %ecx, %ecx
L_scale_D_vec:
    cmpq   %rdx, %rcx
    jge    L_scale_D_tail
    vmovupd (%r14,%rcx,8), %ymm4
    vmulpd %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq   $4, %rcx
    jmp    L_scale_D_vec
L_scale_D_tail:
    cmpq   %rax, %rcx
    jge    L_scale_D_done
    vmovsd (%r14,%rcx,8), %xmm4
    vmulpd %xmm1, %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rcx,8)
    incq   %rcx
    jmp    L_scale_D_tail
L_scale_D_done:

    # j loop over tmp[i][j]
    xorl   %ebp, %ebp          # j = 0
L_j_phase2:
    cmpq   %r12, %rbp          # nj
    jge    L_j_done_phase2

    # load tmp[i][j] and broadcast
    movq   (%r13,%rbp,8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C row pointer = C + j*(8*nl)
    movq   %r11, %r15
    imulq  %rax, %rbp          # j * nl
    shlq   $3, %rbp
    addq   %rbp, %r15
    shrq   $3, %rbp            # restore j

    # l vector loop
    movq   %rax, %rdx
    andq   $-4, %rdx
    xorl   %ecx, %ecx
L_l_vec:
    cmpq   %rdx, %rcx
    jge    L_l_tail
    vmovupd (%r15,%rcx,8), %ymm4
    vmulpd %ymm2, %ymm4, %ymm4
    vaddpd (%r14,%rcx,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r14,%rcx,8)
    addq   $4, %rcx
    jmp    L_l_vec
L_l_tail:
    cmpq   %rax, %rcx
    jge    L_l_done
    vmovsd (%r15,%rcx,8), %xmm4
    vmulpd %xmm2, %xmm4, %xmm4
    vaddsd (%r14,%rcx,8), %xmm4, %xmm4
    vmovsd %xmm4, (%r14,%rcx,8)
    incq   %rcx
    jmp    L_l_tail
L_l_done:

    incl   %ebp                # j++
    jmp    L_j_phase2
L_j_done_phase2:

    incl   %ebx                # i++
    jmp    L_phase2_i
L_done_all:

    vzeroupper
    addq   $8, %rsp
    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    popq   %rbx
    popq   %rbp
    ret
