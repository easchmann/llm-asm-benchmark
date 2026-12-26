# ---------------------------------------------------------------------------
#  void mm3(long ni, long nj, long nk, long nl, long nm,
#           double *E, const double *A, const double *B,
#           double *F, const double *C, const double *D, double *G);
#
#  E = A*B   (ni x nk) * (nk x nj)   ->  ni x nj
#  F = C*D   (nj x nm) * (nm x nl)   ->  nj x nl
#  G = E*F   (ni x nj) * (nj x nl)   ->  ni x nl
#
#  All matrices are row-major.  x86-64 System V, GNU assembler (AT&T).
#  AVX/AVX2 are used; the code selects a fused-multiply-add inner loop only
#  when CPUID reports FMA3, otherwise the same kernel with mul+add is used.
# ---------------------------------------------------------------------------

        .text

# ---------------------------------------------------------------------------
#  MATMUL:  C(%rbp) = A(%r15) * B(%rbx)
#     %r12 = M (rows of A and C)
#     %r13 = K (cols of A, rows of B)
#     %r14 = N (cols of B and C)
#
#  Register blocking: 4 rows x 8 columns (with a 4x4 variant for the tail).
#  Output rows are processed in strips of 8 and columns in strips of 32 so
#  that the slices of A and B that are streamed together stay reasonably
#  cache friendly.  Rows past M-1 are mapped to the last real row of A (the
#  result is discarded) and to a scratch buffer on the stack, so the hot
#  loops never need a special remainder path for rows.
#
#  Scratch area used on the stack (relative to %rsp):
#    128..152   A row pointers for rows i..i+3
#    160..184   C row pointers for rows i..i+3
#    192..216   loop variables ii, iend, jj, jend
#    224        saved %rax (i) while the scalar tail runs
#    256..1279  scratch rows (4 * 256 bytes) for out-of-range output rows
# ---------------------------------------------------------------------------

        .macro  MATMUL

        movq    $0, 192(%rsp)           # ii = 0

.Liistrip\@:
        movq    192(%rsp), %rcx         # ii
        cmpq    %r12, %rcx
        jge     .Lmdone\@
        leaq    8(%rcx), %r11           # iend = min(ii+8, M)
        cmpq    %r12, %r11
        jle     .Liendok\@
        movq    %r12, %r11
.Liendok\@:
        movq    %r11, 200(%rsp)         # iend

        movq    $0, 208(%rsp)           # jj = 0

.Ljjstrip\@:
        movq    208(%rsp), %rcx         # jj
        cmpq    %r14, %rcx
        jge     .Lii_next\@
        leaq    32(%rcx), %r11          # jend = min(jj+32, N)
        cmpq    %r14, %r11
        jle     .Ljendok\@
        movq    %r14, %r11
.Ljendok\@:
        movq    %r11, 216(%rsp)         # jend

        movq    192(%rsp), %rax         # i = ii

.Li4\@:
        cmpq    200(%rsp), %rax
        jge     .Ljj_next\@

        # ---- row pointer setup for rows i..i+3 -----------------------
        leaq    -1(%r12), %r11          # M-1
        xorq    %rcx, %rcx              # a = 0
.Lrowsetup\@:
        leaq    (%rax,%rcx), %rdi       # row = i + a
        cmpq    %r11, %rdi
        jle     .Lkeepa\@
        movq    %r11, %rdi              # clamp to last real row for reading A
.Lkeepa\@:
        imulq   %r13, %rdi              # row * K
        leaq    (%r15,%rdi,8), %rdi     # &A[row][0]
        movq    %rdi, 128(%rsp,%rcx,8)  # Aptrs[a]

        leaq    (%rax,%rcx), %rdi       # row = i + a
        cmpq    %r12, %rdi
        jge     .Ldummy\@
        imulq   %r14, %rdi              # row * N
        leaq    (%rbp,%rdi,8), %rdi     # &C[row][0]
        jmp     .Lcset\@
.Ldummy\@:
        # out-of-range output row: use scratch a*256 bytes, offset by -jj*8
        # because the kernels index it with the *column* number.
        movq    %rcx, %rdi
        shlq    $8, %rdi                # a * 256
        leaq    256(%rsp,%rdi), %rdi    # scratch + a*256
        movq    208(%rsp), %r10
        shlq    $3, %r10                # jj * 8
        subq    %r10, %rdi
.Lcset\@:
        movq    %rdi, 160(%rsp,%rcx,8)  # Cptrs[a]
        incq    %rcx
        cmpq    $4, %rcx
        jl      .Lrowsetup\@

        # ---- column loops -------------------------------------------
        movq    208(%rsp), %rdx         # j = jj

.Lj8\@:
        leaq    8(%rdx), %r11
        cmpq    216(%rsp), %r11
        jg      .Lj4\@

        # ============ 4 rows x 8 columns ========================
        movq    128(%rsp), %rsi
        movq    136(%rsp), %rdi
        movq    144(%rsp), %r8
        movq    152(%rsp), %r9
        leaq    (%rbx,%rdx,8), %r10     # &B[0][j]
        movq    %r14, %r11
        shlq    $3, %r11                # row stride of B
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm5, %ymm5, %ymm5
        vxorpd  %ymm6, %ymm6, %ymm6
        vxorpd  %ymm7, %ymm7, %ymm7
        movq    %r13, %rcx
        testq   %rcx, %rcx
        je      .Lk8end\@
        cmpb    $0, 96(%rsp)
        je      .Lk8nf\@
.Lk8f\@:
        vmovupd (%r10), %ymm8
        vmovupd 32(%r10), %ymm9
        vbroadcastsd (%rsi), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm0
        vfmadd231pd %ymm9, %ymm10, %ymm1
        vbroadcastsd (%rdi), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm2
        vfmadd231pd %ymm9, %ymm10, %ymm3
        vbroadcastsd (%r8), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm4
        vfmadd231pd %ymm9, %ymm10, %ymm5
        vbroadcastsd (%r9), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm6
        vfmadd231pd %ymm9, %ymm10, %ymm7
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        addq    $8, %r9
        addq    %r11, %r10
        decq    %rcx
        jnz     .Lk8f\@
        jmp     .Lk8end\@
.Lk8nf\@:
        vmovupd (%r10), %ymm8
        vmovupd 32(%r10), %ymm9
        vbroadcastsd (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm1, %ymm1
        vbroadcastsd (%rdi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm3, %ymm3
        vbroadcastsd (%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm5, %ymm5
        vbroadcastsd (%r9), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        vmulpd  %ymm9, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm7, %ymm7
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        addq    $8, %r9
        addq    %r11, %r10
        decq    %rcx
        jnz     .Lk8nf\@
.Lk8end\@:
        movq    160(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm0, (%rcx)
        vmovupd %ymm1, 32(%rcx)
        movq    168(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm2, (%rcx)
        vmovupd %ymm3, 32(%rcx)
        movq    176(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm4, (%rcx)
        vmovupd %ymm5, 32(%rcx)
        movq    184(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm6, (%rcx)
        vmovupd %ymm7, 32(%rcx)

        addq    $8, %rdx
        jmp     .Lj8\@

.Lj4\@:
        leaq    4(%rdx), %r11
        cmpq    216(%rsp), %r11
        jg      .Ljtail\@

        # ============ 4 rows x 4 columns ========================
        movq    128(%rsp), %rsi
        movq    136(%rsp), %rdi
        movq    144(%rsp), %r8
        movq    152(%rsp), %r9
        leaq    (%rbx,%rdx,8), %r10
        movq    %r14, %r11
        shlq    $3, %r11
        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm4, %ymm4, %ymm4
        vxorpd  %ymm6, %ymm6, %ymm6
        movq    %r13, %rcx
        testq   %rcx, %rcx
        je      .Lk4end\@
        cmpb    $0, 96(%rsp)
        je      .Lk4nf\@
.Lk4f\@:
        vmovupd (%r10), %ymm8
        vbroadcastsd (%rsi), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm0
        vbroadcastsd (%rdi), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm2
        vbroadcastsd (%r8), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm4
        vbroadcastsd (%r9), %ymm10
        vfmadd231pd %ymm8, %ymm10, %ymm6
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        addq    $8, %r9
        addq    %r11, %r10
        decq    %rcx
        jnz     .Lk4f\@
        jmp     .Lk4end\@
.Lk4nf\@:
        vmovupd (%r10), %ymm8
        vbroadcastsd (%rsi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm0, %ymm0
        vbroadcastsd (%rdi), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm2, %ymm2
        vbroadcastsd (%r8), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm4, %ymm4
        vbroadcastsd (%r9), %ymm10
        vmulpd  %ymm8, %ymm10, %ymm11
        vaddpd  %ymm11, %ymm6, %ymm6
        addq    $8, %rsi
        addq    $8, %rdi
        addq    $8, %r8
        addq    $8, %r9
        addq    %r11, %r10
        decq    %rcx
        jnz     .Lk4nf\@
.Lk4end\@:
        movq    160(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm0, (%rcx)
        movq    168(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm2, (%rcx)
        movq    176(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm4, (%rcx)
        movq    184(%rsp), %rcx
        leaq    (%rcx,%rdx,8), %rcx
        vmovupd %ymm6, (%rcx)

        addq    $4, %rdx
        jmp     .Lj4\@

.Ljtail\@:
        cmpq    216(%rsp), %rdx
        jge     .Li4_next\@

        # ============ scalar column tail (1..3 columns) ==========
        movq    %rax, 224(%rsp)         # save i
        movq    216(%rsp), %r11
        subq    %rdx, %r11              # nr = jend - j
        movq    %r14, %r9
        shlq    $3, %r9                 # row stride of B
        xorq    %r10, %r10              # ia = 0
.Lsrow\@:
        xorq    %rcx, %rcx              # jc = 0
.Lscol\@:
        xorpd   %xmm0, %xmm0            # s = 0
        movq    128(%rsp,%r10,8), %rsi  # ap = Aptrs[ia]
        movq    %rdx, %rdi
        addq    %rcx, %rdi              # j + jc
        leaq    (%rbx,%rdi,8), %rdi     # &B[0][j+jc]
        movq    %r13, %r8               # k = K
        testq   %r8, %r8
        je      .Lskend\@
        cmpb    $0, 96(%rsp)
        je      .Lsknf\@
.Lskf\@:
        vmovsd  (%rdi), %xmm1
        vfmadd231sd (%rsi), %xmm1, %xmm0
        addq    $8, %rsi
        addq    %r9, %rdi
        decq    %r8
        jnz     .Lskf\@
        jmp     .Lskend\@
.Lsknf\@:
        vmovsd  (%rdi), %xmm1
        vmulsd  (%rsi), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    $8, %rsi
        addq    %r9, %rdi
        decq    %r8
        jnz     .Lsknf\@
.Lskend\@:
        movq    160(%rsp,%r10,8), %rax  # cp = Cptrs[ia]
        leaq    (%rax,%rdx,8), %rax     # + j*8
        vmovsd  %xmm0, (%rax,%rcx,8)    # cp[jc] = s
        incq    %rcx
        cmpq    %r11, %rcx
        jl      .Lscol\@
        incq    %r10
        cmpq    $4, %r10
        jl      .Lsrow\@
        movq    224(%rsp), %rax         # restore i

.Li4_next\@:
        addq    $4, %rax
        jmp     .Li4\@

.Ljj_next\@:
        movq    216(%rsp), %r11
        movq    %r11, 208(%rsp)         # jj = jend
        jmp     .Ljjstrip\@

.Lii_next\@:
        movq    200(%rsp), %r11
        movq    %r11, 192(%rsp)         # ii = iend
        jmp     .Liistrip\@

.Lmdone\@:
        .endm

# ---------------------------------------------------------------------------
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbp
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $1344, %rsp

        # ---- store all arguments in a local area --------------------
        movq    %rdi, 0(%rsp)           # ni
        movq    %rsi, 8(%rsp)           # nj
        movq    %rdx, 16(%rsp)          # nk
        movq    %rcx, 24(%rsp)          # nl
        movq    %r8,  32(%rsp)          # nm
        movq    %r9,  40(%rsp)          # E
        movq    1400(%rsp), %rax
        movq    %rax, 48(%rsp)          # A
        movq    1408(%rsp), %rax
        movq    %rax, 56(%rsp)          # B
        movq    1416(%rsp), %rax
        movq    %rax, 64(%rsp)          # F
        movq    1424(%rsp), %rax
        movq    %rax, 72(%rsp)          # C
        movq    1432(%rsp), %rax
        movq    %rax, 80(%rsp)          # D
        movq    1440(%rsp), %rax
        movq    %rax, 88(%rsp)          # G

        # ---- CPUID: is FMA3 available? -----------------------------
        movl    $1, %eax
        cpuid
        testl   $4096, %ecx             # CPUID.01H:ECX bit 12 = FMA
        setne   %al
        movb    %al, 96(%rsp)

        # ============================================================
        #  E = A * B              (ni x nk) * (nk x nj)  ->  ni x nj
        # ============================================================
        movq    0(%rsp), %r12           # M = ni
        movq    16(%rsp), %r13          # K = nk
        movq    8(%rsp), %r14           # N = nj
        movq    48(%rsp), %r15          # A
        movq    56(%rsp), %rbx          # B
        movq    40(%rsp), %rbp          # E
        MATMUL

        # ============================================================
        #  F = C * D              (nj x nm) * (nm x nl)  ->  nj x nl
        # ============================================================
        movq    8(%rsp), %r12           # M = nj
        movq    32(%rsp), %r13          # K = nm
        movq    24(%rsp), %r14          # N = nl
        movq    72(%rsp), %r15          # C
        movq    80(%rsp), %rbx          # D
        movq    64(%rsp), %rbp          # F
        MATMUL

        # ============================================================
        #  G = E * F              (ni x nj) * (nj x nl)  ->  ni x nl
        # ============================================================
        movq    0(%rsp), %r12           # M = ni
        movq    8(%rsp), %r13           # K = nj
        movq    24(%rsp), %r14          # N = nl
        movq    40(%rsp), %r15          # E
        movq    64(%rsp), %rbx          # F
        movq    88(%rsp), %rbp          # G
        MATMUL

        addq    $1344, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        popq    %rbp
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
