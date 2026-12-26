# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# SysV AMD64 calling convention.
# On entry:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack (relative to rsp at entry, i.e. before this function pushes
#   anything): 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D
#
# Computes:
#   tmp = alpha * A * B        (ni x nj)
#   D   = tmp * C + beta * D   (ni x nl)
#
# Register usage after prologue (7 pushes -> 56 bytes pushed):
#   r10 = ni
#   r11 = nj
#   r12 = nk   (only needed during phase 1)
#   r13 = nl
#   r14 = tmp
#   r15 = A    (only needed during phase 1)
#   rbx = B    (only needed during phase 1)
#   rbp = C    (only needed during phase 2)
#   D pointer is stashed on the stack and reloaded for phase 2 into r12
#   (safe to reuse r12 once phase 1 is finished, since nk is no longer needed).

.globl mm2
.text
.p2align 4
mm2:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    push %rax               # 7th push, keeps stack 16-byte aligned, used as scratch slot

    # After 7 pushes (56 bytes), original stack args (at 8/16/24 relative to
    # entry rsp) are now at 64/72/80 relative to current rsp.
    movq %rdi, %r10          # ni
    movq %rsi, %r11          # nj
    movq %rdx, %r12          # nk
    movq %rcx, %r13          # nl
    movq %r8,  %r14          # tmp
    movq %r9,  %r15          # A

    movq 64(%rsp), %rbx      # B
    movq 72(%rsp), %rbp      # C
    movq 80(%rsp), %rax      # D
    movq %rax, 0(%rsp)       # stash D pointer in our scratch slot

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * A * B
    #   for i in 0..ni-1:
    #     zero tmp row i
    #     for k in 0..nk-1:
    #       val = alpha * A[i*nk+k]
    #       for j in 0..nj-1: tmp[i*nj+j] += val * B[k*nj+j]
    # ------------------------------------------------------------------
    xorq %rsi, %rsi                  # i = 0
.p1_i_loop:
    cmpq %r10, %rsi
    jge .p1_done

    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%r14,%rax,8), %rcx         # rcx = &tmp[i*nj]

    xorq %rdx, %rdx
    vxorpd %ymm2, %ymm2, %ymm2
.p1_zero_loop:
    movq %r11, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .p1_zero_tail
    vmovupd %ymm2, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .p1_zero_loop
.p1_zero_tail:
    cmpq %r11, %rdx
    jge .p1_zero_done
    vmovsd %xmm2, (%rcx,%rdx,8)
    incq %rdx
    jmp .p1_zero_tail
.p1_zero_done:

    movq %rsi, %rax
    imulq %r12, %rax
    leaq (%r15,%rax,8), %rdi         # rdi = &A[i*nk]

    xorq %r9, %r9                    # k = 0
.p1_k_loop:
    cmpq %r12, %r9
    jge .p1_k_done

    vmovsd (%rdi,%r9,8), %xmm3
    vmulsd %xmm0, %xmm3, %xmm3        # val = alpha * A[i*nk+k]
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm4   # broadcast val to 4 lanes

    movq %r9, %rax
    imulq %r11, %rax
    leaq (%rbx,%rax,8), %r8          # r8 = &B[k*nj]

    xorq %rdx, %rdx                  # j = 0
.p1_j_loop:
    movq %r11, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .p1_j_tail
    vmovupd (%r8,%rdx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rcx,%rdx,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .p1_j_loop
.p1_j_tail:
    cmpq %r11, %rdx
    jge .p1_j_done
    vmovsd (%r8,%rdx,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd (%rcx,%rdx,8), %xmm6
    vaddsd %xmm6, %xmm5, %xmm6
    vmovsd %xmm6, (%rcx,%rdx,8)
    incq %rdx
    jmp .p1_j_tail
.p1_j_done:
    incq %r9
    jmp .p1_k_loop
.p1_k_done:
    incq %rsi
    jmp .p1_i_loop
.p1_done:

    # ------------------------------------------------------------------
    # Phase 2: D = tmp * C + beta * D
    #   for i in 0..ni-1:
    #     D row *= beta
    #     for j in 0..nj-1:
    #       val = tmp[i*nj+j]
    #       for l in 0..nl-1: D[i*nl+l] += val * C[j*nl+l]
    # ------------------------------------------------------------------
    movq 0(%rsp), %r12               # r12 = D (nk no longer needed)

    vmovddup %xmm1, %xmm7
    vinsertf128 $1, %xmm7, %ymm7, %ymm7   # ymm7 = beta broadcast (4 lanes)

    xorq %rsi, %rsi                  # i = 0
.p2_i_loop:
    cmpq %r10, %rsi
    jge .p2_done

    movq %rsi, %rax
    imulq %r13, %rax
    leaq (%r12,%rax,8), %rcx         # rcx = &D[i*nl]

    xorq %rdx, %rdx
.p2_scale_loop:
    movq %r13, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .p2_scale_tail
    vmovupd (%rcx,%rdx,8), %ymm5
    vmulpd %ymm7, %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .p2_scale_loop
.p2_scale_tail:
    cmpq %r13, %rdx
    jge .p2_scale_done
    vmovsd (%rcx,%rdx,8), %xmm5
    vmulsd %xmm1, %xmm5, %xmm5
    vmovsd %xmm5, (%rcx,%rdx,8)
    incq %rdx
    jmp .p2_scale_tail
.p2_scale_done:

    movq %rsi, %rax
    imulq %r11, %rax
    leaq (%r14,%rax,8), %rdi         # rdi = &tmp[i*nj]

    xorq %r8, %r8                    # j = 0
.p2_j_loop:
    cmpq %r11, %r8
    jge .p2_j_done

    vmovsd (%rdi,%r8,8), %xmm3       # val = tmp[i*nj+j]
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm4   # broadcast val

    movq %r8, %rax
    imulq %r13, %rax
    leaq (%rbp,%rax,8), %r9          # r9 = &C[j*nl]  (A no longer needed, reuse r9... but r9 also used as k earlier in phase1; fine, phase1 done)

    xorq %rdx, %rdx                  # l = 0
.p2_l_loop:
    movq %r13, %rax
    subq %rdx, %rax
    cmpq $4, %rax
    jl .p2_l_tail
    vmovupd (%r9,%rdx,8), %ymm5
    vmulpd %ymm4, %ymm5, %ymm5
    vmovupd (%rcx,%rdx,8), %ymm6
    vaddpd %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rcx,%rdx,8)
    addq $4, %rdx
    jmp .p2_l_loop
.p2_l_tail:
    cmpq %r13, %rdx
    jge .p2_l_done
    vmovsd (%r9,%rdx,8), %xmm5
    vmulsd %xmm3, %xmm5, %xmm5
    vmovsd (%rcx,%rdx,8), %xmm6
    vaddsd %xmm6, %xmm5, %xmm6
    vmovsd %xmm6, (%rcx,%rdx,8)
    incq %rdx
    jmp .p2_l_tail
.p2_l_done:
    incq %r8
    jmp .p2_j_loop
.p2_j_done:
    incq %rsi
    jmp .p2_i_loop
.p2_done:

    pop %rax
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    vzeroupper
    ret
