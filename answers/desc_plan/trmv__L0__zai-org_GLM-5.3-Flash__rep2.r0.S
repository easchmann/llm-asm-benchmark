# void trmv(long n, const double *L, const double *x, double *y)
#
# Lower-triangular matrix-vector product, row-major L, element (i,j) at
# L[i*n + j], only j <= i is valid.  For each row i (length i+1):
#   - a vector part of floor((i+1)/4) 4-double blocks (AVX 256-bit FMA),
#     unrolled by 2 (8 doubles/iter) with two independent accumulators,
#     plus one peeled 4-double block when the block count is odd;
#   - a scalar tail of (i+1) & 3 doubles (vmovsd/vmulsd/vaddsd).
# The vector part never touches column > i (4*full <= i+1), so plain
# unaligned loads are safe; no masking, no over-reads.
#
# Registers (System V in: rdi=n, rsi=L, rdx=x, rcx=y):
#   rdi  n (kept)
#   rsi  L base (kept)
#   rdx  x base (kept)
#   rcx  running y pointer (y + 8*i)
#   rbx  row counter i              (callee-saved)
#   r12  start of current L row     (callee-saved)
#   r13  running L pointer          (callee-saved)
#   r14  running x pointer          (callee-saved)
#   rax  scratch (i*n, vector pair counter)
#   r10  full = (i+1)/4 vector iterations for current row
#   r9   rem  = (i+1)&3  scalar tail iterations for current row
#   ymm0,ymm1 dot accumulators; ymm2..ymm5 scratch; xmm2..xmm4 scratch
#
# GNU assembler, AT&T syntax, x86-64 Linux.

    .text
    .globl trmv
    .type  trmv, @function
trmv:
    push %rbx
    push %r12
    push %r13
    push %r14

    xor  %ebx, %ebx                  # i = 0

.Lrow_loop:
    # --- per-row setup ---
    mov  %rbx, %rax                  # rax = i
    imul %rdi, %rax                  # rax = i*n
    lea  (%rsi,%rax,8), %r12         # r12 = L + i*n*8 (row start)
    mov  %r12, %r13                  # r13 = running pointer into L row
    mov  %rdx, %r14                  # r14 = running pointer into x

    lea  1(%rbx), %r10
    shr  $2, %r10                    # r10 = full = (i+1)/4
    lea  1(%rbx), %r9
    and  $3, %r9                     # r9  = rem  = (i+1)&3

    vxorpd %ymm0, %ymm0, %ymm0       # accumulators start at 0
    vxorpd %ymm1, %ymm1, %ymm1

    # --- vector loop, unrolled by 2: 8 doubles per iteration ---
    mov  %r10, %rax
    shr  $1, %rax                    # rax = full / 2
    test %rax, %rax
    jz   .Lodd_block
.Lvec8:
    vmovupd    (%r13),   %ymm2       # L row elements j..j+3
    vmovupd    (%r14),   %ymm3       # x elements     j..j+3
    vmovupd  32(%r13),   %ymm4       # L row elements j+4..j+7
    vmovupd  32(%r14),   %ymm5       # x elements     j+4..j+7
    vfmadd231pd %ymm3, %ymm2, %ymm0  # ymm0 += L * x   (first half)
    vfmadd231pd %ymm5, %ymm4, %ymm1  # ymm1 += L * x   (second half)
    add  $64, %r13
    add  $64, %r14
    dec  %rax
    jnz  .Lvec8

    # --- peeled single 4-double block when full is odd ---
.Lodd_block:
    test $1, %r10
    jz   .Lreduce
    vmovupd    (%r13), %ymm2
    vmovupd    (%r14), %ymm3
    vfmadd231pd %ymm3, %ymm2, %ymm0
    add  $32, %r13
    add  $32, %r14

    # --- horizontal reduction of the vector accumulators into xmm0 ---
    # (harmless identity when the row had no full vectors: result is 0)
.Lreduce:
    vaddpd      %ymm1, %ymm0, %ymm0  # [s0,s1,s2,s3]
    vextractf128 $1, %ymm0, %xmm2    # [s2,s3]
    vaddpd      %xmm2, %xmm0, %xmm0  # [s0+s2, s1+s3]
    vhaddpd     %xmm0, %xmm0, %xmm0  # both lanes = total sum

    # --- scalar tail: 0..3 elements ---
    test %r9, %r9
    jz   .Lstore
.Ltail_loop:
    vmovsd    (%r13), %xmm4          # L[i*n + j]
    vmulsd    (%r14), %xmm4, %xmm4   # * x[j]
    vaddsd    %xmm4, %xmm0, %xmm0    # accumulate
    add  $8, %r13
    add  $8, %r14
    dec  %r9
    jnz  .Ltail_loop

    # --- store y[i] and advance to next row ---
.Lstore:
    vmovsd %xmm0, (%rcx)
    add  $8, %rcx                    # advance y pointer one double
    inc  %rbx                        # i++
    cmp  %rdi, %rbx
    jl   .Lrow_loop

    vzeroupper
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    ret
    .size trmv, .-trmv
