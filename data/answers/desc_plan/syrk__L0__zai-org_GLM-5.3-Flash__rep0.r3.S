# syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# Computes, for 0 <= j <= i < n:
#   C[i*n+j] = beta*C[i*n+j] + alpha * sum_k A[i*m+k]*A[j*m+k]
# Only the lower triangle (j <= i) of C is written; upper entries untouched.
#
# GNU assembler, AT&T syntax, x86-64 System V. Uses AVX (incl. ymm vmaskmovpd loads).
# Restructured so that each lower-triangle C entry is computed as
#   beta*C_old + alpha*(dot product over k)
# with both A rows read contiguously along k (vectorizable), fusing the
# beta-scaling pass into the final store.

    .text
    .globl syrk
    .type  syrk, @function
syrk:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    sub    $16, %rsp
    mov    %rdi, (%rsp)           # [rsp] = n (saved across whole call)

    # rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
    mov    %rsi, %r14
    shl    $3, %r14               # r14 = ms8 = 8*m (A row stride in bytes)
    mov    (%rsp), %r15
    shl    $3, %r15               # r15 = ns8 = 8*n (C row stride in bytes)
    mov    %rdx, %rbx             # rbx = pointer to start of C row i
    mov    %rcx, %rbp             # rbp = A base pointer
    mov    %rcx, %r12             # r12 = pointer to A row i
    xor    %rdi, %rdi             # rdi = i (row index, counts up)

.Louter:
    mov    %rdi, %rax
    inc    %rax                   # rax = jc = i+1  (j = 0..i for row i)
    mov    %rbp, %r13             # r13 = A row for current j (starts at row 0)
    mov    %rbx, %rcx             # rcx = cursor into C row i
.Ljloop:
    cmp    $4, %rax
    jge    .Lblock                # full 4-row block while jc >= 4
    test   %rax, %rax
    je     .Lnexti                # row done

    # ---------------- tail path: 1..3 remaining j, one at a time ----------------
.Ltail_j:
    mov    %r13, %r8              # r8 = A row j
    mov    %r12, %rdx             # rdx = cursor along A row i
    mov    %r14, %rsi
    shr    $3, %rsi
    and    $3, %rsi               # rem = m & 3
    je     .Ltail_nomask
    shl    $5, %rsi               # byte offset rem*32 into mask table
    lea    .Lmask(%rip), %r9
    vmovdqu (%r9,%rsi), %ymm7
.Ltail_nomask:
    vpxor  %ymm8, %ymm8, %ymm8
    mov    %r14, %rsi
    shr    $5, %rsi               # m >> 2 full-vector iterations
    je     .Ltail_rem
.Ltail_k:
    vmovupd (%rdx), %ymm4
    vmovupd (%r8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm8, %ymm8
    add    $32, %rdx
    add    $32, %r8
    dec    %rsi
    jne    .Ltail_k
.Ltail_rem:
    mov    %r14, %rsi
    shr    $3, %rsi
    and    $3, %rsi
    je     .Ltail_fin
    vmaskmovpd (%rdx), %ymm7, %ymm4      # masked lanes -> 0, no read past row end
    vmaskmovpd (%r8), %ymm7, %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm8, %ymm8
.Ltail_fin:
    vextractf128 $1, %ymm8, %xmm2       # horizontal sum -> scalar dot
    vaddpd %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2          # alpha * dot
    vmovsd (%rcx), %xmm3                # C value
    vmulsd %xmm1, %xmm3, %xmm3          # beta * C
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add    $8, %rcx
    add    %r14, %r13
    dec    %rax
    jne    .Ltail_j

.Lnexti:
    add    %r15, %rbx             # advance C row pointer
    add    %r14, %r12             # advance A row i pointer
    inc    %rdi                   # i++
    cmp    (%rsp), %rdi
    jne    .Louter

    add    $16, %rsp
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret

    # ---------------- full 4-row block path (jc >= 4) ----------------
    # Accumulators ymm8..ymm11 correspond to A rows j, j+1, j+2, j+3
    # respectively (all <= row i, so all reads stay inside A).
.Lblock:
    mov    %r14, %rsi
    shr    $3, %rsi
    and    $3, %rsi               # rem = m & 3
    je     .Lblock_nomask
    shl    $5, %rsi
    lea    .Lmask(%rip), %rdx
    vmovdqu (%rdx,%rsi), %ymm7
.Lblock_nomask:
    mov    %r12, %rdx             # cursor along A row i
    mov    %r13, %r8              # r8 = A row j
    lea    (%r13,%r14), %r9       # r9 = A row j+1
    lea    (%r13,%r14,2), %r10    # r10 = A row j+2
    lea    (%r9,%r14), %r11       # r11 = A row j+3
    vpxor  %ymm8, %ymm8, %ymm8
    vpxor  %ymm9, %ymm9, %ymm9
    vpxor  %ymm10, %ymm10, %ymm10
    vpxor  %ymm11, %ymm11, %ymm11
    mov    %r14, %rsi
    shr    $5, %rsi               # m >> 2 full-vector iterations
    je     .Lblock_rem
.Lblock_k:
    vmovupd (%rdx), %ymm4
    vmovupd (%r8), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm8, %ymm8
    vmovupd (%r9), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm9, %ymm9
    vmovupd (%r10), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm10, %ymm10
    vmovupd (%r11), %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm11, %ymm11
    add    $32, %rdx
    add    $32, %r8
    add    $32, %r9
    add    $32, %r10
    add    $32, %r11
    dec    %rsi
    jne    .Lblock_k
.Lblock_rem:
    mov    %r14, %rsi
    shr    $3, %rsi
    and    $3, %rsi
    je     .Lblock_fin
    vmaskmovpd (%rdx), %ymm7, %ymm4
    vmaskmovpd (%r8), %ymm7, %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm8, %ymm8
    vmaskmovpd (%r9), %ymm7, %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm9, %ymm9
    vmaskmovpd (%r10), %ymm7, %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm10, %ymm10
    vmaskmovpd (%r11), %ymm7, %ymm5
    vmulpd %ymm5, %ymm4, %ymm6
    vaddpd %ymm6, %ymm11, %ymm11

.Lblock_fin:
    # ---- finish j + 0 (A row j, accumulator ymm8) ----
    vextractf128 $1, %ymm8, %xmm2
    vaddpd %xmm8, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add    $8, %rcx
    # ---- finish j + 1 (A row j+1, accumulator ymm9) ----
    vextractf128 $1, %ymm9, %xmm2
    vaddpd %xmm9, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add    $8, %rcx
    # ---- finish j + 2 (A row j+2, accumulator ymm10) ----
    vextractf128 $1, %ymm10, %xmm2
    vaddpd %xmm10, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add    $8, %rcx
    # ---- finish j + 3 (A row j+3, accumulator ymm11) ----
    vextractf128 $1, %ymm11, %xmm2
    vaddpd %xmm11, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmulsd %xmm0, %xmm2, %xmm2
    vmovsd (%rcx), %xmm3
    vmulsd %xmm1, %xmm3, %xmm3
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rcx)
    add    $8, %rcx

    lea    (%r13,%r14,4), %r13    # advance r13 by 4 A rows
    sub    $4, %rax
    jmp    .Ljloop

    # Mask table for vmaskmovpd remainder (rem = m & 3 elements of one 4-lane vector).
    # Entry rem has the low `rem` 64-bit elements all-ones (sign bit set), rest zero.
    .section .rodata
    .align 32
.Lmask:
    .quad  0, 0, 0, 0             # rem = 0 (never used)
    .quad  -1, 0, 0, 0            # rem = 1
    .quad  -1, -1, 0, 0           # rem = 2
    .quad  -1, -1, -1, 0          # rem = 3

    .section .note.GNU-stack,"",@progbits
