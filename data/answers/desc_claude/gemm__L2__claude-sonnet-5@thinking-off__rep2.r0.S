# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx = C
#   r8  = A
#   r9  = B
#
# C = alpha * A*B + beta * C
#
# Algorithm: for each row i:
#   scale C[i,:] by beta
#   for each k:
#     bcast = alpha * A[i,k]
#     C[i,:] += bcast * B[k,:]

    .text
    .globl gemm
    .type gemm,@function

gemm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save args to callee-saved regs
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # C
    movq    %r8,  %r14      # A
    movq    %r9,  %r15      # B

    # alpha in xmm0, beta in xmm1; keep them broadcast in ymm regs
    vbroadcastsd %xmm0, %ymm8   # ymm8 = alpha broadcast
    vbroadcastsd %xmm1, %ymm9   # ymm9 = beta broadcast
    vmovsd  %xmm0, %xmm10, %xmm10  # keep scalar alpha in xmm10 (unused combine)
    movq    %xmm0, %rax          # not used, just placeholder (won't use)

    # We need scalar alpha for per-element multiply with A[i,k].
    # Keep alpha scalar in xmm0 safe copy -> use xmm11
    vmovapd %xmm0, %xmm11      # alpha scalar
    # beta scalar for tail already in xmm9 (lower lane) - but ymm9 broadcast fine too.

    testq   %r10, %r10
    jle     .Ldone
    testq   %r11, %r11
    jle     .Ldone

    movq    %r11, %rbx       # nj
    leaq    (,%rbx,8), %rbp  # row stride for C and B in bytes = nj*8
    # Actually B row stride = nj*8 too (B is nk x nj)
    movq    %rbp, %r9        # reuse r9 as C/B row byte stride (nj*8)

    movq    %r12, %rdx       # nk (loop count placeholder, reuse later)

    xorq    %rcx, %rcx       # i = 0
.Lrow_loop:
    cmpq    %r10, %rcx
    jge     .Ldone

    # pointer to C row i: C + i*nj
    movq    %rcx, %rax
    imulq   %rbx, %rax       # i*nj
    leaq    (%r13,%rax,8), %r8   # Crow = C + i*nj*8  (r8 now Crow pointer)

    # pointer to A row i: A + i*nk
    movq    %rcx, %rax
    imulq   %r12, %rax       # i*nk
    leaq    (%r14,%rax,8), %rdi  # Arow = A + i*nk*8

    # --- scale Crow by beta ---
    xorq    %rsi, %rsi       # j = 0
.Lscale_loop_avx:
    movq    %rbx, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lscale_tail
    vmovupd (%r8,%rsi,8), %ymm1
    vmulpd  %ymm9, %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .Lscale_loop_avx
.Lscale_tail:
    cmpq    %rbx, %rsi
    jge     .Lscale_done
    vmovsd  (%r8,%rsi,8), %xmm1
    vmulsd  %xmm9, %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rsi,8)
    incq    %rsi
    jmp     .Lscale_tail
.Lscale_done:

    # --- accumulate: for k in 0..nk: Crow += (alpha*A[i,k]) * Brow_k ---
    xorq    %r9, %r9         # k = 0
.Lk_loop:
    cmpq    %r12, %r9
    jge     .Lrow_next

    # scalar = alpha * A[i,k]
    vmovsd  (%rdi,%r9,8), %xmm2
    vmulsd  %xmm11, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm3    # broadcast scalar

    # pointer to Brow k: B + k*nj
    movq    %r9, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %rdx  # Brow pointer

    xorq    %rsi, %rsi       # j = 0
.Lj_loop_avx:
    movq    %rbx, %rax
    subq    %rsi, %rax
    cmpq    $4, %rax
    jl      .Lj_tail
    vmovupd (%r8,%rsi,8), %ymm4
    vmovupd (%rdx,%rsi,8), %ymm5
    vfmadd231pd %ymm3, %ymm5, %ymm4   # ymm4 += ymm3*ymm5
    vmovupd %ymm4, (%r8,%rsi,8)
    addq    $4, %rsi
    jmp     .Lj_loop_avx
.Lj_tail:
    cmpq    %rbx, %rsi
    jge     .Lj_done
    vmovsd  (%r8,%rsi,8), %xmm4
    vmovsd  (%rdx,%rsi,8), %xmm5
    vfmadd231sd %xmm3, %xmm5, %xmm4
    vmovsd  %xmm4, (%r8,%rsi,8)
    incq    %rsi
    jmp     .Lj_tail
.Lj_done:

    incq    %r9
    jmp     .Lk_loop

.Lrow_next:
    incq    %rcx
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size gemm,.-gemm
