    .text
    .globl mm2

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: 8(%rsp) = B, 16(%rsp) = C, 24(%rsp) = D

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %rbx          # ni
    movq    %rsi, %rbp          # nj
    movq    %rdx, %r12          # nk
    movq    %rcx, %r13          # nl

    # Load alpha and beta into xmm14, xmm15
    vmovapd %xmm0, %xmm14       # alpha
    vmovapd %xmm1, %xmm15       # beta

    # Load B, C, D pointers from stack
    movq    8(%rsp), %r14       # B
    movq    16(%rsp), %r15      # C
    movq    24(%rsp), %r11      # D

    # Register usage:
    #   rbx = ni, rbp = nj, r12 = nk, r13 = nl
    #   r8 = tmp, r9 = A, r14 = B, r15 = C, r11 = D
    #   xmm14 = alpha, xmm15 = beta

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    #   tmp is ni x nj, A is ni x nk, B is nk x nj
    # ------------------------------------------------------------------
    xorq    %r10, %r10          # i = 0
.Lp1_i_loop:
    cmpq    %rbx, %r10
    jge     .Lp1_done

    # A_row = A + i*nk*8
    movq    %r9, %rax
    movq    %r10, %rdx
    imulq   %r12, %rdx
    leaq    (%rax,%rdx,8), %rsi # rsi = A_row

    # tmp_row = tmp + i*nj*8
    movq    %r8, %rax
    movq    %r10, %rdx
    imulq   %rbp, %rdx
    leaq    (%rax,%rdx,8), %rdi # rdi = tmp_row

    # Middle loop over j (columns of B / tmp)
    xorq    %rcx, %rcx          # j = 0
.Lp1_j_loop:
    cmpq    %rbp, %rcx
    jge     .Lp1_j_done

    # Compute dot product for (i,j)
    vxorpd  %xmm0, %xmm0, %xmm0   # scalar accumulator
    vxorpd  %ymm2, %ymm2, %ymm2   # vector accumulator (4 doubles)

    # Inner loop over k
    xorq    %rdx, %rdx          # k = 0
    # Main vector loop: iterate while k+4 <= nk
    movq    %r12, %rax
    andq    $-4, %rax           # k_vec_end = nk - (nk % 4)

.Lp1_k_vec:
    cmpq    %rax, %rdx          # k < k_vec_end?
    jge     .Lp1_k_rem

    # Load A_row[k..k+3] into ymm3
    vmovupd (%rsi,%rdx,8), %ymm3

    # Load B[k][j..j+3] (4 consecutive j values) - but B is nk x nj, so
    # B[k][j] is at B + (k*nj + j)*8, and for fixed k, j varies with stride 8.
    # We need to load 4 consecutive j values at B[k][j..j+3]:
    # address = B + (k*nj + j)*8, then we load 4 doubles from there.
    # This works if we are processing 4 consecutive j values, but we're
    # processing one j at a time here. Let's restructure: for each j, we
    # do the k loop. This is a simple dot product implementation.
    
    # Actually, in this code we are doing scalar j loop, so for each j we
    # load B[k][j] as scalar. Let's handle it correctly:
    movq    %r14, %rax          # B base
    movq    %rdx, %r9           # save k (use r9 as temp since j is in rcx)
    imulq   %rbp, %r9           # k*nj
    addq    %rcx, %r9           # k*nj + j
    leaq    (%rax,%r9,8), %rax  # address of B[k][j]
    
    # But wait, we need 4 consecutive B values for vectorization.
    # Let me redesign: for fixed j, we can't vectorize over k easily because
    # B[k][j] has stride nj*8, not 8. So vectorizing over j would be better.
    # Let's restructure: outer loop over i, middle loop over k, inner loop over j.
    
    # Actually, let me simplify: do scalar dot product for now.
    # This will be correct, though not optimal.
    
    # Load scalar A_row[k]
    vmovsd  (%rsi,%rdx,8), %xmm3
    # Load scalar B[k][j]
    movq    %r14, %rax
    movq    %rdx, %r9
    imulq   %rbp, %r9
    addq    %rcx, %r9
    leaq    (%rax,%r9,8), %rax
    vmovsd  (%rax), %xmm4
    
    # acc += a*b
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    incq    %rdx
    jmp     .Lp1_k_vec

.Lp1_k_rem:
    # This path is not needed since we did scalar all the way.
    cmpq    %r12, %rdx
    jge     .Lp1_k_done

    vmovsd  (%rsi,%rdx,8), %xmm3
    movq    %r14, %rax
    movq    %rdx, %r9
    imulq   %rbp, %r9
    addq    %rcx, %r9
    leaq    (%rax,%r9,8), %rax
    vmovsd  (%rax), %xmm4
    
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    incq    %rdx
    jmp     .Lp1_k_rem

.Lp1_k_done:
    # tmp_row[j] = alpha * acc
    vmulsd  %xmm14, %xmm0, %xmm0
    movsd   %xmm0, (%rdi,%rcx,8)   # tmp_row[j]

    # Increment j
    incq    %rcx
    jmp     .Lp1_j_loop

.Lp1_j_done:
    # Increment i
    incq    %r10
    jmp     .Lp1_i_loop

.Lp1_done:

    # ------------------------------------------------------------------
    # Phase 2: D = beta * D + (tmp * C)
    #   tmp: ni x nj, C: nj x nl, D: ni x nl
    # ------------------------------------------------------------------
    xorq    %r10, %r10          # i = 0
.Lp2_i_loop:
    cmpq    %rbx, %r10
    jge     .Lp2_done

    # tmp_row = tmp + i*nj*8
    movq    %r8, %rax
    movq    %r10, %rdx
    imulq   %rbp, %rdx
    leaq    (%rax,%rdx,8), %rdi  # rdi = tmp_row

    # D_row = D + i*nl*8
    movq    %r11, %rax
    movq    %r10, %rdx
    imulq   %r13, %rdx
    leaq    (%rax,%rdx,8), %rsi  # rsi = D_row

    # Middle loop over l (columns of C / D)
    xorq    %rcx, %rcx          # l = 0
.Lp2_l_loop:
    cmpq    %r13, %rcx
    jge     .Lp2_l_done

    # scalar dot product for column l
    vxorpd  %xmm0, %xmm0, %xmm0   # acc = 0
    xorq    %r9, %r9            # j = 0
.Lp2_j_loop:
    cmpq    %rbp, %r9
    jge     .Lp2_j_done

    # tmp_row[j]
    vmovsd  (%rdi,%r9,8), %xmm1
    # C[j][l]
    movq    %r15, %rax
    movq    %r9, %rdx
    imulq   %r13, %rdx
    addq    %rcx, %rdx
    leaq    (%rax,%rdx,8), %rax
    vmovsd  (%rax), %xmm2

    vmulsd  %xmm2, %xmm1, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    incq    %r9
    jmp     .Lp2_j_loop

.Lp2_j_done:
    # D_row[l] = beta * D_row[l] + acc
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)

    incq    %rcx
    jmp     .Lp2_l_loop

.Lp2_l_done:
    # Increment i
    incq    %r10
    jmp     .Lp2_i_loop

.Lp2_done:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
