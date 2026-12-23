# syrk — GNU assembler, AT&T syntax, x86-64 System V
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   C[i][j] = beta*C[i][j] + alpha * sum_k A[i][k]*A[j][k]   for j <= i
#   Upper triangle of C left untouched.
#
# Uses AVX/AVX2 only (no AVX-512, no FMA3 assumed).
#
# Register usage:
#   callee-saved: rbx = n, rbp = m, r12 = C, r13 = A,
#                 r14 = &A[i][0] (row i, recomputed/repaired per row),
#                 r15 = scratch (row base of C i, then 24*m correction)
#   scratch:      rdi = i, r8 = group/tail column counter,
#                 rax = k counters, r10/r9/rdx/rcx = &A[j0+c][0],
#                 r11 = &C[i][col]
#   vector:       ymm3 = alpha broadcast, ymm4 = beta broadcast,
#                 ymm5 = A chunk, ymm6..ymm9 = 4 accumulators,
#                 ymm10 = temp, xmm2 = tail scalar accumulator,
#                 xmm10..xmm15 = kernel scalar accumulator / reduction temps

    .text
    .globl syrk
    .type syrk, @function
    .p2align 4
syrk:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx                  # rbx = n
    mov     %rsi, %rbp                  # rbp = m
    mov     %rdx, %r12                  # r12 = C
    mov     %rcx, %r13                  # r13 = A
    vbroadcastsd %xmm0, %ymm3          # ymm3 = alpha
    vbroadcastsd %xmm1, %ymm4          # ymm4 = beta
    xor     %edi, %edi                  # i = 0

.Lrow:
    # r14 = A + i*8*m   (start of row i of A)
    mov     %rdi, %rax
    imul    %rbp, %rax
    shl     $3, %rax
    lea     (%r13,%rax), %r14
    # r15 = C + i*8*n   (start of row i of C); r11 = r15
    mov     %rdi, %rax
    imul    %rbx, %rax
    shl     $3, %rax
    lea     (%r12,%rax), %r15
    mov     %r15, %r11                  # r11 = &C[i][0], advances per column group
    # number of 4-column groups: floor((i+1)/4); zero for i < 3
    mov     %rdi, %r8
    inc     %r8
    shr     $2, %r8
    # A column-group base pointers for columns j0..j0+3 (initially rows 0..3)
    mov     %rbp, %rax
    shl     $3, %rax                    # 8*m bytes = one row of A
    mov     %r13, %r10
    lea     (%r13,%rax), %r9
    lea     (%r13,%rax,2), %rdx
    lea     (%rdx,%rax), %rcx
    test    %r8, %r8
    jz      .Ltail

.Lgroup:
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %ymm7, %ymm7, %ymm7
    vxorpd  %ymm8, %ymm8, %ymm8
    vxorpd  %ymm9, %ymm9, %ymm9
    vxorpd  %xmm12, %xmm12, %xmm12
    vxorpd  %xmm13, %xmm13, %xmm13
    vxorpd  %xmm14, %xmm14, %xmm14
    vxorpd  %xmm15, %xmm15, %xmm15
    # vector k loop: chunks of 4 doubles
    mov     %rbp, %rax
    and     $-4, %rax                   # bound = m & ~3
    jz      .Lks_pre
.Lkv:
    vmovupd (%r14), %ymm5
    vmovupd (%r10), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    vmovupd (%r9), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm7, %ymm7
    vmovupd (%rdx), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8
    vmovupd (%rcx), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm9, %ymm9
    add     $32, %r14
    add     $32, %r10
    add     $32, %r9
    add     $32, %rdx
    add     $32, %rcx
    sub     $4, %rax
    jnz     .Lkv
.Lks_pre:
    # scalar k remainder: m & 3 (<= 3) elements
    mov     %rbp, %rax
    and     $3, %rax
    jz      .Lkdone
.Lks:
    vmovsd  (%r14), %xmm5
    vmovsd  (%r10), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm12, %xmm12
    vmovsd  (%r9), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm13, %xmm13
    vmovsd  (%rdx), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm14, %xmm14
    vmovsd  (%rcx), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm15, %xmm15
    add     $8, %r14
    add     $8, %r10
    add     $8, %r9
    add     $8, %rdx
    add     $8, %rcx
    dec     %rax
    jnz     .Lks
.Lkdone:
    # r14 advanced by 8*m bytes during the dot products: restore to row i start
    mov     %rbp, %rax
    shl     $3, %rax
    sub     %rax, %r14
    # A_j pointers advanced 8*m (one row) this group, but the next group's
    # columns are 4 rows down: add 24*m bytes to each of r10/r9/rdx/rcx.
    lea     (%rax,%rax,2), %r15         # 24*m bytes
    add     %r15, %r10
    add     %r15, %r9
    add     %r15, %rdx
    add     %r15, %rcx
    # horizontal reductions: dot_c = sum(ymm lanes) + scalar remainder
    vextractf128 $1, %ymm6, %xmm10
    vaddpd  %xmm6, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm12, %xmm10, %xmm10     # col j0
    vextractf128 $1, %ymm7, %xmm11
    vaddpd  %xmm7, %xmm11, %xmm11
    vunpckhpd %xmm11, %xmm11, %xmm12
    vaddsd  %xmm12, %xmm11, %xmm11
    vaddsd  %xmm13, %xmm11, %xmm11     # col j0+1
    vextractf128 $1, %ymm8, %xmm12
    vaddpd  %xmm8, %xmm12, %xmm12
    vunpckhpd %xmm12, %xmm12, %xmm13
    vaddsd  %xmm13, %xmm12, %xmm12
    vaddsd  %xmm14, %xmm12, %xmm12     # col j0+2
    vextractf128 $1, %ymm9, %xmm13
    vaddpd  %xmm9, %xmm13, %xmm13
    vunpckhpd %xmm13, %xmm13, %xmm14
    vaddsd  %xmm14, %xmm13, %xmm13
    vaddsd  %xmm15, %xmm13, %xmm13     # col j0+3
    # pack the four dots and update C[i][j0..j0+3]
    vunpcklpd %xmm11, %xmm10, %xmm14   # [d0, d1]
    vunpcklpd %xmm13, %xmm12, %xmm15   # [d2, d3]
    vinsertf128 $1, %xmm15, %ymm14, %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5        # alpha * dots
    vmovupd (%r11), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6        # beta * C
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11)              # all four columns <= i, safe
    add     $32, %r11
    dec     %r8
    jnz     .Lgroup

.Ltail:
    # remaining trailing columns: (i+1) & 3 of them, j = 4*groups .. i
    mov     %rdi, %r8
    inc     %r8
    and     $3, %r8
    jz      .Lrowend
.Ltloop:
    vxorpd  %ymm6, %ymm6, %ymm6
    vxorpd  %xmm2, %xmm2, %xmm2
    mov     %rbp, %rax
    and     $-4, %rax
    jz      .Lts_pre
.Ltv:
    vmovupd (%r14), %ymm5
    vmovupd (%r10), %ymm10
    vmulpd  %ymm5, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm6, %ymm6
    add     $32, %r14
    add     $32, %r10
    sub     $4, %rax
    jnz     .Ltv
.Lts_pre:
    mov     %rbp, %rax
    and     $3, %rax
    jz      .Ltdone
.Lts:
    vmovsd  (%r14), %xmm5
    vmovsd  (%r10), %xmm10
    vmulsd  %xmm5, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm2, %xmm2
    add     $8, %r14
    add     $8, %r10
    dec     %rax
    jnz     .Lts
.Ltdone:
    vextractf128 $1, %ymm6, %xmm10
    vaddpd  %xmm6, %xmm10, %xmm10
    vunpckhpd %xmm10, %xmm10, %xmm11
    vaddsd  %xmm11, %xmm10, %xmm10
    vaddsd  %xmm2, %xmm10, %xmm10      # full dot product
    vmulsd  %xmm3, %xmm10, %xmm10      # * alpha
    vmovsd  (%r11), %xmm11
    vmulsd  %xmm4, %xmm11, %xmm11      # * beta
    vaddsd  %xmm10, %xmm11, %xmm11
    vmovsd  %xmm11, (%r11)             # single-double store at j <= i
    add     $8, %r11
    # r14 advanced 8*m bytes this column: restore to row i start
    mov     %rbp, %rax
    shl     $3, %rax
    sub     %rax, %r14
    # r10 advanced exactly 8*m: now at row j+1 for the next column
    dec     %r8
    jnz     .Ltloop

.Lrowend:
    inc     %rdi
    cmp     %rbx, %rdi
    jl      .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
.Lend_syrk:
    .size syrk, .Lend_syrk-syrk
