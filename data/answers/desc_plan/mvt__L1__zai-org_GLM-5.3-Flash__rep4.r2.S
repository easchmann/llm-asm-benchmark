# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes, for each row i:
#   x1[i] += sum_j A[i][j] * y_1[j]
# and for each column i:
#   x2[i] += sum_j A[j][i] * y_2[j]
#
# GNU as, AT&T syntax, System V AMD64. AVX/AVX2 only; no FMA3,
# no AVX-512, no calls. All vector memory access uses unaligned forms.

    .text
    .globl  mvt
    .type   mvt, @function
mvt:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # %rdi = n (kept as canonical n throughout)
    # %r15 = n*8, row stride of A in bytes
    mov     %rdi, %r15
    shl     $3, %r15

/* ------------------------------------------------------------------ */
/* PART 1: x1[i] += dot(row i of A, y_1)                               */
/*   %r12 = running pointer into A                                     */
/*   %r13 = running pointer into x1                                    */
/*   %r14 = running pointer into y_1 (reset to %rcx each row)          */
/*   %rbx = remaining row count                                        */
/*                                                                     */
/* IMPORTANT: ymm0/ymm1 hold the vector partials; the scalar tail is   */
/* accumulated in a SEPARATE register (xmm5) so that neither the       */
/* tail products nor the zeroing of the upper bits by VEX-encoded      */
/* scalar ops can corrupt any vector partial sums. The vector part is  */
/* fully reduced to a scalar BEFORE the tail sum is added.             */
/* ------------------------------------------------------------------ */
    mov     %rdi, %rbx              # row counter
    mov     %r9, %r12               # A row base
    mov     %rsi, %r13              # x1 pointer
.Lrow_loop:
    vxorpd  %ymm0, %ymm0, %ymm0     # accumulator 0
    vxorpd  %ymm1, %ymm1, %ymm1     # accumulator 1
    vxorpd  %xmm5, %xmm5, %xmm5     # scalar tail accumulator
    mov     %rcx, %r14              # y_1, restart at j = 0

    # vector loop: two 4-double chunks per iteration = 8 doubles,
    # so the iteration count is n >> 3 (exact bound).
    mov     %rdi, %rax
    shr     $3, %rax
    je      .Ltail1
.Lvec1:
    vmovupd (%r12), %ymm2
    vmulpd  (%r14), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r12), %ymm3
    vmulpd  32(%r14), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %r12
    add     $64, %r14
    dec     %rax
    jne     .Lvec1

    # scalar tail: (n & 7) leftover elements, into the dedicated
    # accumulator %xmm5 (ymm0/ymm1 lanes stay intact).
.Ltail1:
    mov     %rdi, %rax
    and     $7, %rax
    je      .Lred1
.Ltailloop1:
    vmovsd  (%r12), %xmm4
    vmulsd  (%r14), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5
    add     $8, %r12
    add     $8, %r14
    dec     %rax
    jne     .Ltailloop1

    # Horizontal reduction of ymm1:ymm0 -> full dot product in xmm0[63:0]
.Lred1:
    vaddpd  %ymm1, %ymm0, %ymm0     # merge the two accumulators
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     # [a+c, b+d]
    vhaddpd %xmm0, %xmm0, %xmm0     # lane 0 = total sum of the 4 lanes
    vaddsd  %xmm5, %xmm0, %xmm0     # add the scalar-tail sum (vector part
                                    # is fully reduced here, so zeroing
                                    # of ymm0's upper bits is harmless)

    # x1[i] += dot
    vmovsd  (%r13), %xmm2
    vaddsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)
    add     $8, %r13

    # Exactly n*8 bytes of A were consumed in this row
    # (64*(n>>3) + 8*(n&7)), so %r12 already points at the next row.
    dec     %rbx
    jne     .Lrow_loop

/* ------------------------------------------------------------------ */
/* PART 2: x2[i] += sum_j A[j][i] * y_2[j]                             */
/* Full blocks: process B = 16 consecutive columns i0..i0+15 at a      */
/* time. For each j, A[j][i0..i0+15] is contiguous: broadcast y_2[j]   */
/* and accumulate into 16 doubles held in ymm0..ymm3.                  */
/*   %r10 = A + (current block's first column offset in bytes)         */
/*   %r13 = running pointer into x2 (128 bytes per block)              */
/*   %r12 = per-row pointer into A                                     */
/*   %r14 = running pointer into y_2 (reset to %r8 per block)          */
/*   %rbx = remaining full-block count                                 */
/* ------------------------------------------------------------------ */
    mov     %rdi, %rbx
    shr     $4, %rbx
    je      .Ltailcols

    mov     %rdx, %r13              # x2 block pointer
    mov     %r9, %r10               # A + column offset
.Lblock:
    vmovupd (%r13), %ymm0
    vmovupd 32(%r13), %ymm1
    vmovupd 64(%r13), %ymm2
    vmovupd 96(%r13), %ymm3
    mov     %r10, %r12              # row j base for this block
    mov     %r8, %r14               # y_2, restart at j = 0
    mov     %rdi, %rax              # j loop counter = n

.Ljloop:
    vbroadcastsd (%r14), %ymm4     # y_2[j] into all lanes
    add     $8, %r14
    vmovupd (%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vmovupd 32(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1
    vmovupd 64(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmovupd 96(%r12), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    add     %r15, %r12              # next row (n*8 bytes)
    dec     %rax
    jne     .Ljloop

    vmovupd %ymm0, (%r13)
    vmovupd %ymm1, 32(%r13)
    vmovupd %ymm2, 64(%r13)
    vmovupd %ymm3, 96(%r13)
    add     $128, %r13              # next 16 columns of x2
    add     $128, %r10              # next block's column offset in A
    dec     %rbx
    jne     .Lblock

/* ------------------------------------------------------------------ */
/* PART 2 tail: r = n & 15 leftover columns, traversed scalar over     */
/* the columns but with the same row-major pass over j (one extra      */
/* pass over A, column offset i0 = (n>>4)*16).                         */
/*   %r9  = advancing A row base (unchanged during part 2, starts at A)*/
/*   %r11 = i0*8, fixed byte offset of the tail block                  */
/*   %r10 = tail column count                                          */
/*   %rbx = j counter                                                  */
/*   %r14 = running pointer into y_2                                   */
/* ------------------------------------------------------------------ */
.Ltailcols:
    mov     %rdi, %rax
    and     $15, %rax
    je      .Ldone
    mov     %rax, %r10              # tail column count
    mov     %rdi, %rbx              # j loop counter
    mov     %rdi, %r11
    and     $-16, %r11
    shl     $3, %r11                # i0*8 bytes
    mov     %r8, %r14               # y_2, restart at j = 0
.Ltj:
    vmovsd  (%r14), %xmm3          # y_2[j]
    add     $8, %r14
    lea     (%r9,%r11), %r12        # A + j*n*8 + i0*8 (column base of row j)
    lea     (%rdx,%r11), %r13       # x2 + i0 (recomputed per j)
    mov     %r10, %rax
.Ltc:
    vmovsd  (%r12), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%r13), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13)
    add     $8, %r12                # next column in same row
    add     $8, %r13
    dec     %rax
    jne     .Ltc
    add     %r15, %r9               # next A row base
    dec     %rbx
    jne     .Ltj

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   mvt, .-mvt
