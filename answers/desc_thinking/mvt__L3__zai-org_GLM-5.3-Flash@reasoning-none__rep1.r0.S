# =============================================================================
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#
# Computes (PolyBench-style "mvt"):
#
#     for (i = 0; i < n; i++)
#         for (j = 0; j < n; j++) {
#             x1[i] += A[i*n + j] * y_1[j];   /* row i of A   */
#             x2[i] += A[j*n + i] * y_2[j];   /* column i of A */
#         }
#
# Strategy:
#   * x1 part:  one vector dot product per A row (unit stride) + a single
#               horizontal reduction per row.
#   * x2 part:  the transpose access A[j][i] is turned into unit stride by
#               looping j in the outer loop and updating the whole x2 vector
#               ("AXPY" over A row j scaled by y_2[j]).
#   * Vectorized with 256-bit AVX, < 8 leftover elements handled scalar.
#     No AVX-512, no FMA, no function calls.
#
# System V AMD64 args: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
# =============================================================================

        .text
        .p2align 5
        .globl  mvt
        .type   mvt, @function
mvt:
        .byte 0xf3, 0x0f, 0x1e, 0xfa     # endbr64 (NOP on non-CET CPUs)

        push    %rbx
        push    %rbp
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbx               # rbx = n
        test    %rbx, %rbx
        jz      .Ldone                   # defensive (spec guarantees n >= 1)

        mov     %rcx, %r13               # r13 = y_1 base
        mov     %r9,  %rbp               # rbp = A base
        mov     %rbx, %r15
        shl     $3,  %r15                # r15 = 8*n = A row stride in bytes
        mov     %rbx, %r14
        and     $-8, %r14                # r14 = n & ~7  (8-wide main loop count)

# ----------------------------------------------------------------------------
# Kernel 1:  x1[i] += dot( A row i , y_1 )
# ----------------------------------------------------------------------------
        mov     %rbx, %rdi               # row counter
.Lk1_row:
        vxorpd  %ymm0, %ymm0, %ymm0      # acc0 = 0
        vxorpd  %ymm1, %ymm1, %ymm1      # acc1 = 0
        mov     %r9,  %r10               # r10 -> A row i
        mov     %r13, %r11               # r11 -> y_1
        mov     %r14, %rcx               # main loop count (multiples of 8)
        test    %rcx, %rcx
        jz      .Lk1_tail

        .p2align 4
.Lk1_vec:
        vmovupd (%r10),  %ymm2           # A[i, j..j+3]
        vmulpd  (%r11),  %ymm2, %ymm2    #    * y_1[j..j+3]
        vaddpd  %ymm2,   %ymm0, %ymm0    # acc0 +=
        vmovupd 32(%r10), %ymm3          # A[i, j+4..j+7]
        vmulpd  32(%r11), %ymm3, %ymm3
        vaddpd  %ymm3,   %ymm1, %ymm1    # acc1 +=
        add     $64, %r10
        add     $64, %r11
        sub     $8,  %rcx
        jnz     .Lk1_vec

.Lk1_tail:
        vxorpd  %xmm6, %xmm6, %xmm6      # scalar accumulator (0 even if unused)
        mov     %rbx, %rcx
        and     $7,  %ecx                # n % 8 remaining elements
        jz      .Lk1_hsum
.Lk1_tloop:
        vmovsd  (%r10), %xmm2            # A[i, j]
        vmulsd  (%r11), %xmm2, %xmm2     #    * y_1[j]
        vaddsd  %xmm2,  %xmm6, %xmm6
        add     $8,  %r10
        add     $8,  %r11
        dec     %rcx
        jnz     .Lk1_tloop

.Lk1_hsum:
        vaddpd  %ymm1, %ymm0, %ymm0      # merge the two accumulators
        vextractf128 $1, %ymm0, %xmm2    # high 128 bits
        vaddpd  %xmm0, %xmm2, %xmm2      # pair up lanes
        vhaddpd %xmm2, %xmm2, %xmm2      # horizontal add (both lanes = total)
        vaddsd  %xmm6, %xmm2, %xmm2      # + scalar remainder
        vaddsd  (%rsi), %xmm2, %xmm2     # + old x1[i]
        vmovsd  %xmm2, (%rsi)            # store new x1[i]
        add     $8,  %rsi                # next x1 element
        add     %r15, %r9                # next A row
        dec     %rdi
        jnz     .Lk1_row

# ----------------------------------------------------------------------------
# Kernel 2:  x2[i] += A[j][i] * y_2[j] for every j
#            (sweep of A row j times x2: all accesses unit stride)
# ----------------------------------------------------------------------------
        mov     %rbp, %r9                # r9 -> A row j (starts at row 0)
        mov     %rbx, %r10               # j loop counter
.Lk2_row:
        vbroadcastsd (%r8), %ymm5        # b = y_2[j] in all lanes
        mov     %rdx, %r11               # r11 -> x2[0]
        mov     %r14, %rcx               # main loop count (multiples of 8)
        test    %rcx, %rcx
        jz      .Lk2_tail

        .p2align 4
.Lk2_vec:
        vmovupd (%r11),  %ymm6           # x2[i..i+3]
        vmulpd  (%r9),   %ymm5, %ymm2    # A[j, i..i+3] * b
        vaddpd  %ymm2,   %ymm6, %ymm6
        vmovupd %ymm6,  (%r11)           # store back
        vmovupd 32(%r11), %ymm7          # x2[i+4..i+7]
        vmulpd  32(%r9),  %ymm5, %ymm3
        vaddpd  %ymm3,   %ymm7, %ymm7
        vmovupd %ymm7,  32(%r11)
        add     $64, %r9
        add     $64, %r11
        sub     $8,  %rcx
        jnz     .Lk2_vec

.Lk2_tail:
        mov     %rbx, %rcx
        and     $7,  %ecx                # n % 8 remaining elements
        jz      .Lk2_next
.Lk2_tloop:
        vmovsd  (%r9),  %xmm2            # A[j, i]
        vmulsd  %xmm5,  %xmm2, %xmm2     #    * y_2[j]
        vaddsd  (%r11), %xmm2, %xmm2     # + x2[i]
        vmovsd  %xmm2,  (%r11)           # store x2[i]
        add     $8,  %r9
        add     $8,  %r11
        dec     %rcx
        jnz     .Lk2_tloop

.Lk2_next:
        add     $8,  %r8                 # next y_2 element / next A row
        dec     %r10
        jnz     .Lk2_row

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %rbp
        pop     %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
