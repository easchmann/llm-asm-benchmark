# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Computes:
#   y[0..n-1] = 0
#   for i in [0, m):
#       tmp[i] = sum_j A[i*n+j] * x[j]
#       y[j]  += A[i*n+j] * tmp[i]   for all j in [0, n)
#
# System V AMD64 args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
#
# Register usage:
#   rbx = y base pointer (preserved)
#   r12 = loop counter for i (counts down from m)
#   r13 = n
#   r15 = A base pointer
#   r8  = pointer to current row of A (A + i*n)
#   r9  = moving pointer into tmp (tmp + i)
#   rdx = scratch (x pointer / y pointer in inner loops)
#   rcx = x base pointer (kept intact for every i iteration)
#   rax, rdi, rsi, r10 : scratch / loop counters / moving pointers
#
# Vectorization: AVX 256-bit (4 doubles per iteration), scalar tail.
# The dot product accumulator (per-lane partial sums) is horizontally
# reduced to a single scalar before being stored in tmp[i].

    .text
    .globl atax
    .type  atax, @function

atax:
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r15

    movq    %r8,  %rbx          # y base
    movq    %rdx, %r15          # A base
    movq    %rsi, %r13          # n
    movq    %rdi, %r12          # m (loop counter i)
    movq    %r15, %r8           # r8 = current row pointer of A (row 0)

    #--------------------------------------------------------------
    # Zero y[0..n-1]
    #--------------------------------------------------------------
    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rbx, %rdi          # moving pointer into y
    movq    %r13, %rax          # remaining count

.Lzero_vec:
    cmpq    $4, %rax
    jb      .Lzero_tail
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Lzero_vec

.Lzero_tail:
    testq   %rax, %rax
    je      .Lzero_done
.Lzero_s:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rax
    jne     .Lzero_s
.Lzero_done:

    #--------------------------------------------------------------
    # Main loop over i
    #--------------------------------------------------------------
.Louter:
    # ---------- Phase 1: tmp[i] = sum_j A[i*n+j] * x[j] ----------
    movq    %rcx, %rdi          # moving pointer into x
    movq    %r8,  %rsi          # moving pointer into current A row
    vxorpd  %ymm1, %ymm1, %ymm1 # 4 per-lane partial sums
    movq    %r13, %rax          # remaining count = n

.Ldot_vec:
    cmpq    $4, %rax
    jb      .Ldot_tail
    vmovupd (%rsi), %ymm2       # A row elements
    vmulpd  (%rdi), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Ldot_vec

.Ldot_tail:
    testq   %rax, %rax
    je      .Ldot_reduce
.Ldot_s:
    vmovsd  (%rsi), %xmm2
    vmulsd  (%rdi), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jne     .Ldot_s

.Ldot_reduce:
    # Horizontal reduction of ymm1's four 64-bit lanes into xmm1 lane 0.
    vextractf128 $1, %ymm1, %xmm2   # high 128 bits (lanes 2,3)
    vaddpd  %xmm2, %xmm1, %xmm1     # lane0 = s0+s2, lane1 = s1+s3
    vpermilpd $1, %xmm1, %xmm2      # swap lanes within xmm
    vaddsd  %xmm2, %xmm1, %xmm1     # total sum in xmm1 lane 0

    vmovsd  %xmm1, (%r9)            # tmp[i] = dot product result
    vbroadcastsd %xmm1, %ymm3       # broadcast tmp[i] to all lanes

    # ---------- Phase 2: y[j] += tmp[i] * A[i*n+j] ----------
    movq    %rbx, %rdi          # moving pointer into y
    movq    %r8,  %rsi          # moving pointer into current A row
    movq    %r13, %rax          # remaining count = n

.Lscale_vec:
    cmpq    $4, %rax
    jb      .Lscale_tail
    vmovupd (%rsi), %ymm2       # A row elements
    vmulpd  %ymm3, %ymm2, %ymm4 # tmp[i] * A[..j..]
    vmovupd (%rdi), %ymm5       # y[j..]
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rax
    jmp     .Lscale_vec

.Lscale_tail:
    testq   %rax, %rax
    je      .Lscale_done
.Lscale_s:
    vmovsd  (%rsi), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  (%rdi), %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rax
    jne     .Lscale_s

.Lscale_done:
    addq    $8, %r9             # advance tmp pointer (tmp[i+1])
    leaq    (%r8,%r13,8), %r8   # advance row pointer by n doubles
    decq    %r12
    jne     .Louter

    vzeroupper
    popq    %r15
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size atax, .-atax
