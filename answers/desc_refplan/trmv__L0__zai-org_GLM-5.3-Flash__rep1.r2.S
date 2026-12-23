# void trmv(long n, const double *L, const double *x, double *y)
# Computes y[i] = sum_{j=0..i} L[i*n+j] * x[j], lower triangle, row-major.
# Only columns j <= i of L are read; entries above the diagonal are ignored.
# GNU assembler, AT&T syntax, System V x86-64, AVX.

    .text
    .globl trmv
    .type  trmv, @function

# Inputs: %rdi = n, %rsi = L, %rdx = x, %rcx = y
# Register usage:
#   %rbx = n (callee-saved, saved/restored)
#   %rdi = row stride in bytes (8*n)
#   %r8  = row index i
#   %r9  = column index j
#   %r10 = i + 1 (number of valid entries in this row)
#   %r11 = (i+1) & ~3 (count handled by the vector loop)
#   %rsi = pointer to start of current row of L
#   %ymm0 = accumulator, %ymm1/%ymm2 = vector temporaries
trmv:
    push %rbx

    mov  %rdi, %rbx                   # %rbx = n
    lea  (,%rdi,8), %rdi              # %rdi = 8*n (row stride in bytes)
    xor  %r8d, %r8d                   # i = 0

.Louter:
    lea  1(%r8), %r10                 # %r10 = i + 1
    mov  %r10, %r11
    and  $-4, %r11                    # %r11 = largest multiple of 4 <= i+1

    vpxor %xmm0, %xmm0, %xmm0         # zero accumulator (all 256 bits)
    xor  %r9d, %r9d                   # j = 0

    # Vector part: j = 0 .. %r11-1, 4 columns at a time
.Lvec:
    cmp  %r11, %r9
    jae  .Lreduce
    vmovupd (%rsi,%r9,8), %ymm1       # L[i][j..j+3]
    vmovupd (%rdx,%r9,8), %ymm2       # x[j..j+3]
    vmulpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    add  $4, %r9
    jmp  .Lvec

    # Reduce the 4-lane accumulator to a scalar:
    #   after vaddpd:  %xmm0 = {s0+s2, s1+s3}
    #   one vhaddpd:   both lanes = (s0+s2)+(s1+s3) = total
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1     # %xmm1 = {s2, s3}
    vaddpd %xmm1, %xmm0, %xmm0        # %xmm0 = {s0+s2, s1+s3}
    vhaddpd %xmm0, %xmm0, %xmm0       # %xmm0 = total in both lanes

    # Scalar tail: j = %r11 .. i
.Ltail:
    cmp  %r10, %r9
    jae  .Lstore
    vmovsd (%rdx,%r9,8), %xmm1        # x[j]
    vmulsd (%rsi,%r9,8), %xmm1, %xmm1 # * L[i][j]
    vaddsd %xmm1, %xmm0, %xmm0
    inc  %r9
    jmp  .Ltail

.Lstore:
    vmovsd %xmm0, (%rcx,%r8,8)        # y[i] = sum
    add  %rdi, %rsi                   # advance row pointer by 8*n bytes
    inc  %r8
    cmp  %rbx, %r8
    jb   .Louter

    vzeroupper
    pop  %rbx
    ret

    .size trmv, .-trmv
