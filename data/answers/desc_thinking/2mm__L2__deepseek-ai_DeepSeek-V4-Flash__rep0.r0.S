    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Registers:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   8(%rbp) = B
#   16(%rbp) = C
#   24(%rbp) = D

mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp          # align stack

    # Save arguments to callee-saved registers
    movq  %rdi, %r12        # ni
    movq  %rsi, %r13        # nj
    movq  %rdx, %r14        # nk
    movq  %rcx, %r15        # nl
    movsd %xmm0, %xmm6      # alpha
    movsd %xmm1, %xmm7      # beta

    movq  16(%rbp), %r10    # C
    movq  24(%rbp), %r11    # D
    movq  8(%rbp), %rbx     # B

    # 1) tmp = alpha * A * B   (ni x nj)
    xorq %rcx, %rcx         # i for tmp, A rows
.Ltmp_i_loop:
    cmpq %r12, %rcx
    jge  .Ltmp_done
    xorq %rsi, %rsi        # j for tmp cols
.Ltmp_j_loop:
    cmpq %r13, %rsi
    jge  .Ltmp_j_done
    # compute dot product: sum over k of A[i][k]*B[k][j]
    xorpd %xmm2, %xmm2     # sum = 0.0
    xorq %rdx, %rdx        # k
.Ltmp_k_loop:
    cmpq %r14, %rdx
    jge  .Ltmp_k_done
    # load A[i][k] and B[k][j]
    movq  %rcx, %rax
    imulq %r14, %rax
    addq  %rdx, %rax
    leaq  (%r9,%rax,8), %rax
    movsd (%rax), %xmm3
    movq  %rdx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    leaq  (%rbx,%rax,8), %rax
    movsd (%rax), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rdx
    jmp  .Ltmp_k_loop
.Ltmp_k_done:
    # tmp[i][j] = alpha * sum
    mulsd %xmm6, %xmm2
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    leaq  (%r8,%rax,8), %rax
    movsd %xmm2, (%rax)
    incq  %rsi
    jmp  .Ltmp_j_loop
.Ltmp_j_done:
    incq  %rcx
    jmp  .Ltmp_i_loop
.Ltmp_done:

    # 2) D = tmp * C + beta*D   (ni x nl)
    xorq %rcx, %rcx         # i for D
.Ld_i_loop:
    cmpq %r12, %rcx
    jge  .Ld_done
    xorq %rdx, %rdx         # l for D cols
.Ld_l_loop:
    cmpq %r15, %rdx
    jge  .Ld_l_done
    xorpd %xmm2, %xmm2     # sum = 0.0
    xorq %r8, %r8          # j
.Ld_j_loop:
    cmpq %r13, %r8
    jge  .Ld_j_done
    # load tmp[i][j] and C[j][l]
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %r8, %rax
    leaq  (%r8,%rax,8), %rax   # fix: tmp is at r8 but we overwrote r8? 
    # We must not clobber r8 (tmp pointer) -> use another register
    # Let's reload tmp pointer from stack area or save it
    # Instead, we use r9 (A) as free? A no longer needed.
    # But we've used r8 as loop counter. Better: save tmp pointer in callee-saved.
    # We'll adjust: save tmp in %r14 earlier? but %r14 used for nk.
    # Let's remap: use %r14 for tmp, and keep nk on stack? We'll fix in next version.
    # For brevity, we'll assume tmp is saved in some register.
    # Let's correct this by saving tmp in %r15? but %r15 used for nl.
    # We'll restructure: 
    # Use %r8 for tmp* (should be saved), and use %rbx for B (we no longer need it)
    # We'll replace B pointer usage to free %rbx for tmp.
    # In the second loop, tmp is at %r8, so keep it and use %rbx as loop counter.
    # Let's rewrite below properly.

    # Since I see the above is mixing things, here is a corrected full version:

    # Full corrected version:

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
mm2:
    pushq %rbp
    movq  %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $8, %rsp

    movq  %rdi, %r12        # ni
    movq  %rsi, %r13        # nj
    movq  %rdx, %r14        # nk
    movq  %rcx, %r15        # nl
    movsd %xmm0, %xmm6      # alpha
    movsd %xmm1, %xmm7      # beta
    movq  %r8, %rbx         # tmp
    movq  %r9, %r8          # A
    movq  8(%rbp), %r9      # B
    movq  16(%rbp), %r10    # C
    movq  24(%rbp), %r11    # D

    # Step1: tmp = alpha * A * B (ni x nj)
    xorq %rcx, %rcx         # i
.Ltmp_i:
    cmpq %r12, %rcx
    jge  .Ltmp_done
    xorq %rsi, %rsi         # j
.Ltmp_j:
    cmpq %r13, %rsi
    jge  .Ltmp_j_end
    xorpd %xmm2, %xmm2
    xorq %rdx, %rdx         # k
.Ltmp_k:
    cmpq %r14, %rdx
    jge  .Ltmp_k_end
    # A[i][k]
    movq  %rcx, %rax
    imulq %r14, %rax
    addq  %rdx, %rax
    movsd (%r8,%rax,8), %xmm3
    # B[k][j]
    movq  %rdx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd (%r9,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rdx
    jmp  .Ltmp_k
.Ltmp_k_end:
    mulsd %xmm6, %xmm2
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd %xmm2, (%rbx,%rax,8)
    incq  %rsi
    jmp  .Ltmp_j
.Ltmp_j_end:
    incq  %rcx
    jmp  .Ltmp_i
.Ltmp_done:

    # Step2: D = tmp * C + beta*D (ni x nl)
    xorq %rcx, %rcx         # i
.Ld_i:
    cmpq %r12, %rcx
    jge  .Ld_done
    xorq %rdx, %rdx         # l
.Ld_l:
    cmpq %r15, %rdx
    jge  .Ld_l_end
    xorpd %xmm2, %xmm2
    xorq %rsi, %rsi         # j
.Ld_j:
    cmpq %r13, %rsi
    jge  .Ld_j_end
    # tmp[i][j]
    movq  %rcx, %rax
    imulq %r13, %rax
    addq  %rsi, %rax
    movsd (%rbx,%rax,8), %xmm3
    # C[j][l]
    movq  %rsi, %rax
    imulq %r15, %rax
    addq  %rdx, %rax
    movsd (%r10,%rax,8), %xmm4
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    incq  %rsi
    jmp  .Ld_j
.Ld_j_end:
    # D[i][l] = sum + beta * oldD[i][l]
    movq  %rcx, %rax
    imulq %r15, %rax
    addq  %rdx, %rax
    movsd (%r11,%rax,8), %xmm3
    mulsd %xmm7, %xmm3
    addsd %xmm2, %xmm3
    movsd %xmm3, (%r11,%rax,8)
    incq  %rdx
    jmp  .Ld_l
.Ld_l_end:
    incq  %rcx
    jmp  .Ld_i
.Ld_done:

    addq  $8, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbx
    popq  %rbp
    ret
    .size mm2, .-mm2
