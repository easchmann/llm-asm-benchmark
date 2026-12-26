# syrk.S -- x86-64 GNU assembler (AT&T syntax), System V ABI, Linux.
#
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
#   for i = 0 .. n-1:
#     for j = 0 .. i:
#       C[i][j] = beta * C[i][j] + alpha * sum_{k=0}^{m-1} A[i][k] * A[j][k]
#
# C is n x n, A is n x m, row-major doubles.  Only entries of C with j <= i
# are written; entries with j > i are left untouched.  Leaf function (makes
# no calls).  Vector ISA used: AVX only (no FMA instructions, no AVX2-only
# instructions, no AVX-512).
#
# Register map (SysV args): n -> %rdi, m -> %rsi, alpha -> %xmm0,
#                           beta -> %xmm1, C -> %rdx, A -> %rcx

        .text
        .globl  syrk
        .type   syrk, @function
        .p2align 5
syrk:
        endbr64

        # ---- prologue ----
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        push    %rcx            # (%rsp) = A base pointer, needed at every row

        mov     %rsi, %r15
        shl     $3, %r15        # r15 = 8*m   (A row stride in bytes)
        mov     %rsi, %r10
        shr     $3, %r10        # r10 = m >> 3 (number of full 8-element chunks)
        mov     %rsi, %r9
        and     $3, %r9         # r9  = m & 3  (number of scalar tail elements)
        mov     %rdi, %rbx
        shl     $3, %rbx        # rbx = 8*n   (C row stride in bytes)
        mov     %rdx, %rbp      # rbp = current C row pointer
        mov     (%rsp), %r12    # r12 = current A row (i) pointer
        mov     $1, %rsi        # rsi = jlimit = i + 1

.Lrow:                          # ================= C row i =================
        mov     (%rsp), %r13    # r13 = A row j pointer (restarts at row 0)
        mov     %rbp, %rdx      # rdx = &C[i][0]
        mov     %rsi, %rcx      # rcx = jlimit (update j = 0 .. i)
.Lcol:                          # ============ dot(A[i,:], A[j,:]) ==========
        vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator (tail)
        vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator 0
        vxorpd  %ymm5, %ymm5, %ymm5     # vector accumulator 1
        mov     %r12, %rax              # walks A row i
        mov     %r13, %r8               # walks A row j
        test    %r10, %r10
        jz      .Lrem4
        mov     %r10, %r11              # 8-wide chunk counter
        .p2align 4
.Lk8:                                   # 8 elements per iteration
        vmovupd (%rax), %ymm6
        vmulpd  (%r8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        vmovupd 32(%rax), %ymm6
        vmulpd  32(%r8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm5, %ymm5
        add     $64, %rax
        add     $64, %r8
        dec     %r11
        jnz     .Lk8
.Lrem4:                                 # one 4-element chunk when m & 4
        test    $32, %r15
        jz      .Lrem1
        vmovupd (%rax), %ymm6
        vmulpd  (%r8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm4, %ymm4
        add     $32, %rax
        add     $32, %r8
.Lrem1:                                 # remaining m & 3 elements, scalar
        test    %r9, %r9
        jz      .Lacc
        mov     %r9, %r11
        .p2align 4
.Lk1:
        vmovsd  (%rax), %xmm6
        vmulsd  (%r8), %xmm6, %xmm6
        vaddsd  %xmm6, %xmm2, %xmm2
        add     $8, %rax
        add     $8, %r8
        dec     %r11
        jnz     .Lk1
.Lacc:                                  # ---- finish this entry ----
        vextractf128 $1, %ymm4, %xmm3
        vaddpd  %xmm4, %xmm3, %xmm3     # lane-pair sums of ymm4
        vextractf128 $1, %ymm5, %xmm6
        vaddpd  %xmm5, %xmm6, %xmm6     # lane-pair sums of ymm5
        vaddpd  %xmm6, %xmm3, %xmm3
        vunpckhpd %xmm3, %xmm3, %xmm6   # both lanes = high lane
        vaddsd  %xmm6, %xmm3, %xmm3     # full vector sum in lane 0
        vaddsd  %xmm2, %xmm3, %xmm3     # add scalar tail sum
        vmulsd  %xmm0, %xmm3, %xmm3     # * alpha
        vmovsd  (%rdx), %xmm4           # load C[i][j]
        vmulsd  %xmm1, %xmm4, %xmm4     # * beta
        vaddsd  %xmm4, %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)           # store C[i][j]
        add     %r15, %r13              # next A row (j+1)
        add     $8, %rdx                # next C entry
        dec     %rcx
        jnz     .Lcol
        # ---- advance to next row i ----
        add     %r15, %r12              # next A row
        add     %rbx, %rbp              # next C row
        inc     %rsi                    # next row has one more j
        dec     %rdi
        jnz     .Lrow

        # ---- epilogue ----
        vzeroupper
        pop     %rcx
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   syrk, .-syrk

        .section .note.GNU-stack,"",@progbits
