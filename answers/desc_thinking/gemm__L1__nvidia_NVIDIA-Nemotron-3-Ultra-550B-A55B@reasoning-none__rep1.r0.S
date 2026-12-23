#include <immintrin.h>

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# System V AMD64 ABI register mapping:
#   rdi  = ni
#   rsi  = nj
#   rdx  = nk
#   rcx  = alpha (passed in xmm3)
#   r8   = beta  (passed in xmm4)
#   r9   = C
#   [rsp+8] = A  (first stack arg)
#   [rsp+16] = B (second stack arg)

.text
.global gemm
.type   gemm,@function
.align  32

gemm:
    # ------------------------------------------------------------
    # Prologue – save callee-saved registers we will clobber
    # ------------------------------------------------------------
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # ------------------------------------------------------------
    # Argument shuffle – move incoming register args to
    # callee-saved registers so they survive the inner loops.
    # ------------------------------------------------------------
    movq    %rdi, %rbp          # ni
    movq    %rsi, %rbx          # nj
    movq    %rdx, %r12          # nk
    movq    %r9,  %r13          # C
    movq    8(%rsp),  %r14      # A  (saved by caller at [rsp+8] *after* return addr)
    movq    16(%rsp), %r15      # B  (at [rsp+16])

    vmovsd  %xmm3, %xmm5        # alpha  -> xmm5 (scalar)
    vmovsd  %xmm4, %xmm6        # beta   -> xmm6 (scalar)

    vbroadcastsd  %xmm5, %ymm5  # ymm5 = [alpha,alpha,alpha,alpha]
    vbroadcastsd  %xmm6, %ymm6  # ymm6 = [beta, beta,  beta,  beta ]

    # ------------------------------------------------------------
    # Outer loop over i (rows of A / C)
    # ------------------------------------------------------------
    xorq    %rdi, %rdi          # i = 0
.L_outer_i:
    cmpq    %rbp, %rdi
    jge     .L_done_i

    # --------------------------------------------------------
    # C[i][:] *= beta   (vectorised, 4 doubles per iteration)
    # --------------------------------------------------------
    xorq    %rsi, %rsi          # j = 0
.L_beta_vec:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_beta_scalar

    vmovupd (%r13,%rsi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rsi,8)
    addq    $4, %rsi
    jmp     .L_beta_vec
.L_beta_scalar:
    cmpq    %rbx, %rsi
    jge     .L_beta_done
    vmovsd  (%r13,%rsi,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rsi,8)
    incq    %rsi
    jmp     .L_beta_scalar
.L_beta_done:

    # --------------------------------------------------------
    # Inner loop over k
    # --------------------------------------------------------
    xorq    %rdx, %rdx          # k = 0
.L_loop_k:
    cmpq    %r12, %rdx
    jge     .L_done_k

    # broadcast A[i][k]
    vmovsd  (%r14,%rdi,8), %xmm7        # r14 = A, but A is ni*nk, so index = i*nk + k
    # wait: need i*nk + k indexing.  rdi = i, rdx = k, r12 = nk.
    # compute address = A + (i*nk + k)*8
    # We'll keep a running pointer for A row.
    # Better: precompute A_row = A + i*nk before k-loop.
    # Let's restructure: before k-loop, compute A_row_base = r14 + rdi*r12*8.
    # But we are inside k-loop now. Let's fix: move A_row_base setup before k-loop.
    # We'll jump out and restructure.

    # Actually, let's restart the inner loop structure with proper addressing.
    jmp     .L_restructure

.L_restructure:
    # We'll redo from after beta scaling.
    # Compute A_row_base = A + i*nk*8
    movq    %rdi, %rax
    imulq   %r12, %rax                # rax = i * nk
    leaq    (%r14,%rax,8), %r10       # r10 = &A[i][0]

    xorq    %rdx, %rdx                # k = 0
.L_loop_k2:
    cmpq    %r12, %rdx
    jge     .L_done_k2

    # load A[i][k] and broadcast
    vmovsd  (%r10,%rdx,8), %xmm7
    vbroadcastsd %xmm7, %ymm7         # ymm7 = Aik * alpha? wait, multiply by alpha now.
    vmulpd  %ymm5, %ymm7, %ymm7       # ymm7 = alpha * A[i][k]

    # inner loop over j (columns), vectorised by 4
    xorq    %rsi, %rsi                # j = 0
.L_loop_j_vec:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_loop_j_scalar

    # load B[k][j:j+4]
    # B is nk x nj, row-major: B[k][j] at B + (k*nj + j)*8
    # compute B_k_base = B + k*nj*8
    # We'll keep B_k_base in a register, update per k.
    # But we are inside k-loop, so compute B_k_base once per k.
    # Let's compute B_k_base before j-loop.
    jmp     .L_fix_B_addressing

.L_fix_B_addressing:
    # Restructure again: before j-loop, compute B_k_base = B + k*nj*8
    movq    %rdx, %rax
    imulq   %rbx, %rax                # rax = k * nj
    leaq    (%r15,%rax,8), %r11       # r11 = &B[k][0]

    xorq    %rsi, %rsi
.L_loop_j_vec2:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_loop_j_scalar2

    vmovupd (%r11,%rsi,8), %ymm0      # load B[k][j:j+4]
    vfmadd231pd %ymm7, %ymm0, (%r13,%rdi,8)  # wait, C is ni x nj, C[i][j] at C + (i*nj + j)*8
    # Need C_row_base = C + i*nj*8
    # Compute once per i.
    jmp     .L_fix_C_addressing

.L_fix_C_addressing:
    # This is getting messy with jumps. Let's write the whole thing cleanly from scratch.
    # We'll discard the above and write a clean version.
    jmp     .L_clean_start

# ------------------------------------------------------------
# Clean implementation
# ------------------------------------------------------------
.L_clean_start:
    # Registers already saved and args in callee-saved regs:
    # rbp = ni, rbx = nj, r12 = nk
    # r13 = C, r14 = A, r15 = B
    # ymm5 = alpha, ymm6 = beta

    xorq    %rdi, %rdi          # i = 0
.L_i_loop:
    cmpq    %rbp, %rdi
    jge     .L_all_done

    # Scale C[i][:] by beta
    # C_row = C + i*nj
    movq    %rdi, %rax
    imulq   %rbx, %rax          # rax = i * nj
    leaq    (%r13,%rax,8), %rcx # rcx = &C[i][0]  (use rcx as C_row_base)

    xorq    %rsi, %rsi          # j = 0
.L_beta_v:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_beta_s
    vmovupd (%rcx,%rsi,8), %ymm0
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx,%rsi,8)
    addq    $4, %rsi
    jmp     .L_beta_v
.L_beta_s:
    cmpq    %rbx, %rsi
    jge     .L_beta_end
    vmovsd  (%rcx,%rsi,8), %xmm0
    vmulsd  %xmm6, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .L_beta_s
.L_beta_end:

    # A_row = A + i*nk
    movq    %rdi, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %rdx # rdx = &A[i][0]  (use rdx as A_row_base)

    # k-loop
    xorq    %r8, %r8            # k = 0  (use r8 for k)
.L_k_loop:
    cmpq    %r12, %r8
    jge     .L_k_done

    # load A[i][k] and multiply by alpha
    vmovsd  (%rdx,%r8,8), %xmm7
    vbroadcastsd %xmm7, %ymm7
    vmulpd  %ymm5, %ymm7, %ymm7     # ymm7 = alpha * A[i][k]

    # B_row = B + k*nj
    movq    %r8, %rax
    imulq   %rbx, %rax
    leaq    (%r15,%rax,8), %r9      # r9 = &B[k][0]

    # j-loop vectorised
    xorq    %rsi, %rsi              # j = 0
.L_j_vec:
    leaq    32(%rsi), %rax
    cmpq    %rbx, %rax
    ja      .L_j_scalar

    vmovupd (%r9,%rsi,8), %ymm0     # B[k][j:j+4]
    vfmadd231pd %ymm7, %ymm0, (%rcx,%rsi,8)  # C[i][j:j+4] += ymm7 * ymm0
    addq    $4, %rsi
    jmp     .L_j_vec
.L_j_scalar:
    cmpq    %rbx, %rsi
    jge     .L_j_done
    vmovsd  (%r9,%rsi,8), %xmm0
    vfmadd231sd %xmm7, %xmm0, (%rcx,%rsi,8)
    incq    %rsi
    jmp     .L_j_scalar
.L_j_done:

    incq    %r8
    jmp     .L_k_loop
.L_k_done:

    incq    %rdi
    jmp     .L_i_loop
.L_all_done:

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemm, .-gemm
