# void gesummv(long n, double alpha, double beta, const double *A,
#              const double *B, double *tmp, const double *x, double *y)
#
# Computes, for each row i:
#   tmp[i] = sum_j A[i*n+j] * x[j]
#   y[i]   = alpha * tmp[i] + beta * sum_j B[i*n+j] * x[j]
#
# GNU assembler, AT&T syntax, x86-64 Linux, SysV ABI.
# Uses 256-bit AVX (no AVX-512, no FMA requirement).

    .text
    .globl gesummv
    .type  gesummv, @function

# Argument arrival:
#   %rdi  = n
#   %xmm0 = alpha (low 64 bits)
#   %xmm1 = beta  (low 64 bits)
#   %rsi  = A
#   %rdx  = B
#   %rcx  = tmp
#   %r8   = x
#   %r9   = y
#
# Internal register usage (all caller-saved; no calls are made):
#   %rdi  : row counter, counts down from n
#   %rsi  : current A row base (advances by 8*n bytes per row)
#   %rdx  : current B row base (advances by 8*n bytes per row)
#   %rcx  : tmp write pointer (advances 8 bytes per row)
#   %r8   : x base pointer (fixed)
#   %r9   : y write pointer (advances 8 bytes per row)
#   %rax  : byte offset j within current row (j*8)
#   %r10  : vector-phase byte limit for the row: (8*n) & ~31
#   %r11  : row length in bytes, 8*n
#   %xmm0 : alpha (never modified)
#   %xmm1 : beta  (never modified)
#   %ymm2 : vector accumulator for A-sum (lanes 0..3)
#   %ymm3 : vector accumulator for B-sum (lanes 0..3)
#   %xmm6 : scalar accumulator for A-sum tail elements
#   %xmm7 : scalar accumulator for B-sum tail elements
#   %ymm4,%ymm5 : scratch
#
# NOTE: the scalar tail must NOT accumulate directly into %ymm2/%ymm3,
# because VEX-encoded vaddsd/vmulsd zero the upper 128 bits of the
# destination YMM register, which would destroy the vector accumulators.

gesummv:
    # %r11 = 8*n  (row length in bytes; 64-bit arithmetic)
    lea     (%rdi,%rdi,8), %r11

.RowLoop:
    # --- per-row setup ---
    xor     %eax, %eax              # %rax = byte offset j (starts at 0)
    mov     %r11, %r10
    and     $-32, %r10              # vector limit = 32 * floor(n/4)
    vxorpd  %ymm2, %ymm2, %ymm2     # A-sum vector accumulator = 0
    vxorpd  %ymm3, %ymm3, %ymm3     # B-sum vector accumulator = 0
    vxorpd  %xmm6, %xmm6, %xmm6     # A-sum scalar tail accumulator = 0
    vxorpd  %xmm7, %xmm7, %xmm7     # B-sum scalar tail accumulator = 0

    # --- vector phase: 4 doubles per iteration ---
.VecLoop:
    cmp     %r10, %rax
    jae     .Tail                   # zero-trip safe: skips when %r10 == 0
    vmovupd (%r8,%rax,1), %ymm5     # x[j..j+3]
    vmovupd (%rsi,%rax,1), %ymm4    # A[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd (%rdx,%rax,1), %ymm4    # B[i][j..j+3]
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $32, %rax
    jmp     .VecLoop

    # --- scalar tail: 0..3 elements, continues at the same byte offset ---
    # accumulates into %xmm6/%xmm7 to preserve %ymm2/%ymm3 upper lanes
.Tail:
    cmp     %r11, %rax
    jae     .Reduce
    vmovsd  (%r8,%rax,1), %xmm5     # x[j]
    vmovsd  (%rsi,%rax,1), %xmm4    # A[i][j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  (%rdx,%rax,1), %xmm4    # B[i][j]
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm7, %xmm7
    add     $8, %rax
    jmp     .Tail

    # --- horizontal reduction: 4 lanes (plus tail) -> scalar ---
.Reduce:
    vextractf128 $1, %ymm2, %xmm4   # %xmm4 = [s2, s3]
    vaddpd  %xmm4, %xmm2, %xmm2     # [s0+s2, s1+s3]
    vhaddpd %xmm2, %xmm2, %xmm2     # low lane = total vector A-sum

    vextractf128 $1, %ymm3, %xmm5   # %xmm5 = [t2, t3]
    vaddpd  %xmm5, %xmm3, %xmm3     # [t0+t2, t1+t3]
    vhaddpd %xmm3, %xmm3, %xmm3     # low lane = total vector B-sum

    # fold the scalar tail sums (already lane-order independent) into totals
    vaddsd  %xmm6, %xmm2, %xmm2     # A-sum total
    vaddsd  %xmm7, %xmm3, %xmm3     # B-sum total

    # --- combine and store: y[i] = alpha*tmp[i] + beta*B-sum ---
    vmovsd  %xmm2, (%rcx)           # tmp[i] = sumA
    vmulsd  %xmm2, %xmm0, %xmm4     # alpha * tmp[i]
    vmulsd  %xmm3, %xmm1, %xmm5     # beta  * sumB
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9)            # y[i]

    # --- advance row pointers ---
    add     %r11, %rsi              # next A row
    add     %r11, %rdx              # next B row
    add     $8, %rcx                # next tmp element
    add     $8, %r9                 # next y element
    dec     %rdi
    jne     .RowLoop

    ret

    .size  gesummv, .-gesummv
