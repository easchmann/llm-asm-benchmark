/*
 * x86-64 Linux, System V ABI
 * GNU assembler, AT&T syntax
 *
 * void mm3(long ni, long nj, long nk, long nl, long nm,
 *          double *E, const double *A, const double *B,
 *          double *F, const double *C, const double *D, double *G);
 *
 * Computes:
 *   E = A * B   (ni x nk) * (nk x nj) -> ni x nj   (E used as scratch/output)
 *   F = C * D   (nj x nm) * (nm x nl) -> nj x nl   (F used as scratch/output)
 *   G = E * F   (ni x nj) * (nj x nl) -> ni x nl   (G output)
 *
 * Uses AVX (256-bit) for the inner accumulation loops with scalar tails.
 */

    .text
    .globl mm3
    .type mm3, @function

mm3:
    # ---------- Prologue ----------
    # On entry:
    #   rdi = E, rsi = A, rdx = B, rcx = F, r8 = C, r9 = D
    #   [rsp+8]  = G
    #   [rsp+16] = ni
    #   [rsp+24] = nj
    #   [rsp+32] = nk
    #   [rsp+40] = nl
    #   [rsp+48] = nm
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # after 5 pushes, original args are at rsp+40..
    # rsp+48 = G, rsp+56 = ni, rsp+64 = nj, rsp+72 = nk, rsp+80 = nl, rsp+88 = nm

    movq %rdi, %r12   # r12 = E base
    movq %rsi, %r13   # r13 = A base
    movq %rdx, %r14   # r14 = B base
    movq %rcx, %rbx   # rbx = F base  (rbx caller-saved, fine)
    movq %r8,  %rcx   # rcx = C base
    movq %r9,  %rdx   # rdx = D base
    movq 8(%rsp), %rsi    # rsi = G base (reload; overwrites A but A saved in r13)
    movq 48(%rsp), %r15   # r15 = G? no, let's be careful.
    # Re-do cleanly:
    movq %rdi, %r12   # r12 = E
    movq %rsi, %r13   # r13 = A
    movq %rdx, %r14   # r14 = B
    movq %rcx, %r15   # r15 = F
    movq %r8,  %rbx   # rbx = C
    movq %r9,  %rcx   # rcx = D
    movq 8(%rsp), %rdx   # rdx = G
    movq 56(%rsp), %r8   # r8  = ni
    movq 64(%rsp), %r9   # r9  = nj
    movq 72(%rsp), %r10  # r10 = nk  (caller-saved, OK)
    movq 80(%rsp), %r11  # r11 = nl  (caller-saved, OK)
    movq 88(%rsp), %rax  # rax = nm  (caller-saved, OK)

    # Now:
    # r12 = E, r13 = A, r14 = B, r15 = F, rbx = C, rcx = D, rdx = G
    # r8 = ni, r9 = nj, r10 = nk, r11 = nl, rax = nm

    # ---------- GEMM 1: E = A * B ----------
    # rows = ni (r8), cols = nj (r9), red = nk (r10)
    # A is ni x nk, B is nk x nj, E is ni x nj
    call _mm3_gemm1

    # ---------- GEMM 2: F = C * D ----------
    # rows = nj (r9), cols = nl (r11), red = nm (rax)
    # C is nj x nm, D is nm x nl, F is nj x nl
    call _mm3_gemm2

    # ---------- GEMM 3: G = E * F ----------
    # rows = ni (r8), cols = nl (r11), red = nj (r9)
    # E is ni x nj (scratch result), F is nj x nl (scratch result), G is ni x nl
    call _mm3_gemm3

    # ---------- Epilogue ----------
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    ret

/*
 * Helper: _mm3_gemm1 computes E = A * B
 *   E[i][j] = sum_k A[i][k] * B[k][j]
 *   rows = ni, cols = nj, red = nk
 *   A: ni x nk, B: nk x nj, E: ni x nj
 *
 * On entry (from mm3):
 *   r8 = ni, r9 = nj, r10 = nk
 *   r12 = E, r13 = A, r14 = B
 *   rbx = C, rcx = D, rdx = G, r15 = F, r11 = nl, rax = nm
 *
 * This helper clobbers caller-saved regs freely.
 * Uses ymm for 4-wide double accumulation.
 */
_mm3_gemm1:
    # Save caller-saved registers we need across the whole GEMM
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    pushq %r12
    pushq %r13
    pushq %r14
    # Stack now:
    # rsp+8  = ni
    # rsp+16 = nj
    # rsp+24 = nk
    # rsp+32 = nl
    # rsp+40 = nm
    # rsp+48 = C
    # rsp+56 = D
    # rsp+64 = G
    # rsp+72 = E
    # rsp+80 = A
    # rsp+88 = B

    movq 8(%rsp),  %r8    # r8  = ni
    movq 16(%rsp), %r9    # r9  = nj
    movq 24(%rsp), %r10   # r10 = nk
    movq 72(%rsp), %r12   # r12 = E
    movq 80(%rsp), %r13   # r13 = A
    movq 88(%rsp), %r14   # r14 = B

    # r8 = rows (ni), r9 = cols (nj), r10 = red (nk)
    # r12 = E base, r13 = A base, r14 = B base

    # Outer loop: i = 0 .. r8-1
    xorl %ecx, %ecx          # i = 0
_mm3_gemm1_i:
    cmpq %r8, %rcx
    jge _mm3_gemm1_done

    # PA_row = r13 + i * nk * 8
    # PE_row = r12 + i * nj * 8
    movq %r10, %rax
    imulq %rcx, %rax         # rax = i * nk
    leaq (%r13,%rax,8), %r11 # r11 = PA_row  (using r11 as temp for PA_row)
    movq %r9, %rax
    imulq %rcx, %rax         # rax = i * nj
    leaq (%r12,%rax,8), %rbx # rbx = PE_row

    # j loop
    xorl %edx, %edx          # j = 0
_mm3_gemm1_j:
    cmpq %r9, %rdx
    jge _mm3_gemm1_next_i

    # Vector part: if rdx + 4 <= r9
    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg _mm3_gemm1_scalar_j   # if rdx+4 > r9, go to scalar tail

    # Process 4 columns starting at rdx
    # acc = 0 (ymm0)
    vzeroall
    # k loop: k = 0 .. nk-1
    xorl %esi, %esi          # k = 0
_mm3_gemm1_k:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store4

    # a = A[i][k] = PA_row + k*8
    movsd (%r11,%rsi,8), %xmm1
    # bvec = B[k][j0..j0+3] = B + k*nj*8 + j*8
    # B row stride = nj * 8
    movq %r9, %rax
    imulq %rsi, %rax         # rax = k * nj
    leaq (%r14,%rax,8), %rax # rax = B_row_k
    leaq (%rax,%rdx,8), %rax # rax = B_row_k + j*8
    vmovupd (%rax), %ymm1
    # Actually need to load 4 doubles into ymm1 from B row k at column j
    # Let me redo: load B vector into ymm2
    # a scalar in xmm1
    # broadcast a to ymm
    # ymm2 = bvec
    # ymm1 = broadcast(a)
    # vfmadd ymm0, ymm1, ymm2

    # Let me redo the k loop body properly:
_mm3_gemm1_k:
    cmpq %r10, %rsi
    jge _mm3_gemm1_store4

    # a = [PA_row + k*8]
    movsd (%r11,%rsi,8), %xmm3
    # bvec = [B + (k*nj + j)*8], 4 doubles
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r14,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    vmovupd (%rax), %ymm2
    # broadcast a to ymm: vmovsddup then vinsertf128 twice
    vmovsddup (%r11,%rsi,8), %xmm3
    # Actually vmovsddup already broadcasts the double to both lanes of xmm
    # Now get it into ymm:
    vmovdqu ymm1, xmm3       # ymm1 low 128 = xmm3, high 128 = 0? 
    # Better: 
    vinsertf128 ymm1, xmm3, 0
    vinsertf128 ymm1, xmm3, 1
    # Now ymm1 = a,a,a,a
    vfmadd256pd ymm0, ymm1, ymm2
    incq %rsi
    jmp _mm3_gemm1_k

_mm3_gemm1_store4:
    vmovupd (%rbx,%rdx,8), ymm0
    addq $4, %rdx
    jmp _mm3_gemm1_j

_mm3_gemm1_scalar_j:
    # Scalar tail: process 1 column at a time
    # acc = 0.0
    vxorpd %xmm3, %xmm3, %xmm3   # xmm3 = acc
    xorl %esi, %esi              # k = 0
_mm3_gemm1_kscalar:
    cmpq %r10, %rsi
    jge _mm3_gemm1_storescalar
    movsd (%r11,%rsi,8), %xmm1
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r14,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rsi
    jmp _mm3_gemm1_kscalar

_mm3_gemm1_storescalar:
    movsd %xmm3, (%rbx,%rdx,8)
    incq %rdx
    jmp _mm3_gemm1_j

_mm3_gemm1_next_i:
    incq %rcx
    jmp _mm3_gemm1_i

_mm3_gemm1_done:
    vzeroall
    popq %r14
    popq %r13
    popq %r12
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    ret

/*
 * Helper: _mm3_gemm2 computes F = C * D
 *   F[i][j] = sum_k C[i][k] * D[k][j]
 *   rows = nj, cols = nl, red = nm
 *   C: nj x nm, D: nm x nl, F: nj x nl
 *
 * On entry:
 *   r8 = ni, r9 = nj, r10 = nk, r11 = nl, rax = nm
 *   r12 = E, r13 = A, r14 = B, r15 = F, rbx = C, rcx = D, rdx = G
 *
 * For this GEMM: rows=r9(nj), cols=r11(nl), red=rax(nm)
 *   C base = rbx, D base = rcx, F base = r15
 */
_mm3_gemm2:
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rsp+8=ni, 16=nj, 24=nk, 32=nl, 40=nm, 48=C, 56=D, 64=G, 72=E, 80=A, 88=B, 96=F

    movq 16(%rsp), %r8    # r8 = nj (rows)
    movq 32(%rsp), %r9    # r9 = nl (cols)
    movq 40(%rsp), %r10   # r10 = nm (red)
    movq 48(%rsp), %r11   # r11 = C base
    movq 56(%rsp), %r12   # r12 = D base
    movq 96(%rsp), %r13   # r13 = F base

    # r8 = rows, r9 = cols, r10 = red
    # r11 = C, r12 = D, r13 = F

    xorl %ecx, %ecx          # i = 0
_mm3_gemm2_i:
    cmpq %r8, %rcx
    jge _mm3_gemm2_done

    # PC_row = r11 + i * nm * 8
    movq %r10, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r14 # r14 = PC_row
    # PF_row = r13 + i * nl * 8
    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r13,%rax,8), %rbx # rbx = PF_row

    xorl %edx, %edx          # j = 0
_mm3_gemm2_j:
    cmpq %r9, %rdx
    jge _mm3_gemm2_next_i

    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg _mm3_gemm2_scalar_j

    vzeroall
    xorl %esi, %esi          # k = 0
_mm3_gemm2_k:
    cmpq %r10, %rsi
    jge _mm3_gemm2_store4

    vmovsddup (%r14,%rsi,8), %xmm3
    vinsertf128 ymm1, xmm3, 0
    vinsertf128 ymm1, xmm3, 1
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    vmovupd (%rax), %ymm2
    vfmadd256pd ymm0, ymm1, ymm2
    incq %rsi
    jmp _mm3_gemm2_k

_mm3_gemm2_store4:
    vmovupd (%rbx,%rdx,8), ymm0
    addq $4, %rdx
    jmp _mm3_gemm2_j

_mm3_gemm2_scalar_j:
    vxorpd %xmm3, %xmm3, %xmm3
    xorl %esi, %esi
_mm3_gemm2_kscalar:
    cmpq %r10, %rsi
    jge _mm3_gemm2_storescalar
    movsd (%r14,%rsi,8), %xmm1
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rsi
    jmp _mm3_gemm2_kscalar

_mm3_gemm2_storescalar:
    movsd %xmm3, (%rbx,%rdx,8)
    incq %rdx
    jmp _mm3_gemm2_j

_mm3_gemm2_next_i:
    incq %rcx
    jmp _mm3_gemm2_i

_mm3_gemm2_done:
    vzeroall
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    ret

/*
 * Helper: _mm3_gemm3 computes G = E * F
 *   G[i][j] = sum_k E[i][k] * F[k][j]
 *   rows = ni, cols = nl, red = nj
 *   E: ni x nj (scratch), F: nj x nl (scratch), G: ni x nl
 *
 * On entry:
 *   r8 = ni, r9 = nj, r10 = nk, r11 = nl, rax = nm
 *   r12 = E, r13 = A, r14 = B, r15 = F, rbx = C, rcx = D, rdx = G
 */
_mm3_gemm3:
    pushq %r8
    pushq %r9
    pushq %r10
    pushq %r11
    pushq %rax
    pushq %rbx
    pushq %rcx
    pushq %rdx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    # rsp+8=ni, 16=nj, 24=nk, 32=nl, 40=nm, 48=C, 56=D, 64=G, 72=E, 80=A, 88=B, 96=F

    movq 8(%rsp),  %r8    # r8 = ni (rows)
    movq 32(%rsp), %r9    # r9 = nl (cols)
    movq 16(%rsp), %r10   # r10 = nj (red)
    movq 72(%rsp), %r11   # r11 = E base
    movq 96(%rsp), %r12   # r12 = F base
    movq 64(%rsp), %r13   # r13 = G base

    # r8 = rows, r9 = cols, r10 = red
    # r11 = E, r12 = F, r13 = G

    xorl %ecx, %ecx          # i = 0
_mm3_gemm3_i:
    cmpq %r8, %rcx
    jge _mm3_gemm3_done

    # PE_row = r11 + i * nj * 8
    movq %r10, %rax
    imulq %rcx, %rax
    leaq (%r11,%rax,8), %r14 # r14 = PE_row
    # PG_row = r13 + i * nl * 8
    movq %r9, %rax
    imulq %rcx, %rax
    leaq (%r13,%rax,8), %rbx # rbx = PG_row

    xorl %edx, %edx          # j = 0
_mm3_gemm3_j:
    cmpq %r9, %rdx
    jge _mm3_gemm3_next_i

    leaq 4(%rdx), %rax
    cmpq %r9, %rax
    jg _mm3_gemm3_scalar_j

    vzeroall
    xorl %esi, %esi          # k = 0
_mm3_gemm3_k:
    cmpq %r10, %rsi
    jge _mm3_gemm3_store4

    vmovsddup (%r14,%rsi,8), %xmm3
    vinsertf128 ymm1, xmm3, 0
    vinsertf128 ymm1, xmm3, 1
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    vmovupd (%rax), %ymm2
    vfmadd256pd ymm0, ymm1, ymm2
    incq %rsi
    jmp _mm3_gemm3_k

_mm3_gemm3_store4:
    vmovupd (%rbx,%rdx,8), ymm0
    addq $4, %rdx
    jmp _mm3_gemm3_j

_mm3_gemm3_scalar_j:
    vxorpd %xmm3, %xmm3, %xmm3
    xorl %esi, %esi
_mm3_gemm3_kscalar:
    cmpq %r10, %rsi
    jge _mm3_gemm3_storescalar
    movsd (%r14,%rsi,8), %xmm1
    movq %r9, %rax
    imulq %rsi, %rax
    leaq (%r12,%rax,8), %rax
    leaq (%rax,%rdx,8), %rax
    movsd (%rax), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    incq %rsi
    jmp _mm3_gemm3_kscalar

_mm3_gemm3_storescalar:
    movsd %xmm3, (%rbx,%rdx,8)
    incq %rdx
    jmp _mm3_gemm3_j

_mm3_gemm3_next_i:
    incq %rcx
    jmp _mm3_gemm3_i

_mm3_gemm3_done:
    vzeroall
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rdx
    popq %rcx
    popq %rbx
    popq %rax
    popq %r11
    popq %r10
    popq %r9
    popq %r8
    ret

    .section .note.GNU-stack,"",@progbits
