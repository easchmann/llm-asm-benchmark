# heat3d.S — void heat3d(long tsteps, long n, double *A, double *B)
#
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each timestep consists of TWO half-step sweeps (as in Polybench heat-3d):
#   sweep 1: B = A + 0.125*(D_i + D_j + D_k)   (reads A, writes B)
#   sweep 2: A = B + 0.125*(D_i + D_j + D_k)   (reads B, writes A)
# Only interior points 1 <= i,j,k <= n-2 are written; boundary elements of
# both arrays are never touched.
#
# Register assignment (callee-saved):
#   rbx = n, rbp = planeBytes = 8*n*n, r15 = rowBytes = 8*n,
#   r12 = tsteps counter, r13 = src base, r14 = dst base
# Volatile:
#   rax = k index, r8 = center row (i,j), r9 = dest row,
#   r10 = row i+1, r11 = row i-1, rdx = row j+1, rsi = row j-1,
#   rdi = dstMinusSrc (per sweep), rcx = plane interior-row end (per plane)
# Spill slots:
#   [rsp+0]  = k-limit for the vector phase (inter - 3)
#   [rsp+8]  = inter = n-2
#   [rsp+16] = last interior row pointer (absolute)
#   [rsp+24] = half-sweep counter (2 per timestep)
# Vector constants live in ymm12 (0.125) and ymm13 (2.0) for the whole call.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq  $32, %rsp

    movq  %rdi, %r12                 # tsteps
    movq  %rsi, %rbx                 # n
    movq  %rdx, %r13                 # A
    movq  %rcx, %r14                 # B

    # strides
    movq  %rbx, %rax
    imulq %rbx, %rax                 # n*n
    movq  %rax, %rbp
    shlq  $3, %rbp                   # planeBytes = 8*n*n
    movq  %rbx, %r15
    shlq  $3, %r15                   # rowBytes = 8*n

    # loop limits (functions of n only, computed once)
    leaq  -2(%rbx), %rax
    movq  %rax, 8(%rsp)              # inter = n - 2
    leaq  -5(%rbx), %rax
    movq  %rax, (%rsp)               # inter - 3 (vector-phase k limit)

    # materialize constants
    vmovsd .Lc125(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm12       # 0.125
    vmovsd .Lc2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm13       # 2.0

    testq %r12, %r12
    jle   .Ldone

.Lstep:
    movq  $2, 24(%rsp)               # two half-step sweeps per timestep

.Lpass:
    # rdi = dst - src : constant byte offset between the two arrays for
    # this sweep, so the destination row is simply r8 + rdi.
    movq  %r14, %rdi
    subq  %r13, %rdi

    # [rsp+16] = last interior row = src + (n-2)*(planeBytes + rowBytes)
    #            (start of row (i=n-2, j=n-2), i.e. the very last row we touch)
    leaq  (%rbp,%r15), %rdx
    leaq  -2(%rbx), %rax
    imulq %rdx, %rax
    addq  %r13, %rax
    movq  %rax, 16(%rsp)

    # r8 = first interior row: src + planeBytes + rowBytes  (i = 1, j = 1)
    leaq  (%r13,%rbp), %r8
    addq  %r15, %r8

.Lplane:
    # rcx = end bound for interior rows of this plane
    #      = r8 + planeBytes - 2*rowBytes   (start of row (i, j=n-1))
    movq  %r8, %rcx
    addq  %rbp, %rcx
    subq  %r15, %rcx
    subq  %r15, %rcx

.Lrow:
    # per-row base pointers (r8 already points at (i,j,0))
    leaq  (%r8,%rdi),  %r9           # destination row in the other array
    leaq  (%r8,%rbp),  %r10          # row i+1
    movq  %r8, %r11
    subq  %rbp, %r11                 # row i-1
    leaq  (%r8,%r15),  %rdx          # row j+1
    movq  %r8, %rsi
    subq  %r15, %rsi                 # row j-1

    movq  $1, %rax                   # k = 1

.Lvec:
    cmpq  (%rsp), %rax               # while k <= inter-3
    jg    .Lscalar
    vmovupd (%r8,%rax,8),  %ymm0     # center
    vmovupd (%r10,%rax,8), %ymm1     # A[i+1,j,k..k+3]
    vmovupd (%r11,%rax,8), %ymm2     # A[i-1,j,k..k+3]
    vmovupd (%rdx,%rax,8), %ymm3     # A[i,j+1,k..k+3]
    vmovupd (%rsi,%rax,8), %ymm4     # A[i,j-1,k..k+3]
    vmovupd 8(%r8,%rax,8), %ymm5     # A[i,j,k+1..k+4]
    vmovupd -8(%r8,%rax,8), %ymm6    # A[i,j,k-1..k+2]

    vaddpd %ymm2, %ymm1, %ymm1       # up + down
    vmulpd %ymm13, %ymm0, %ymm2      # 2*center
    vsubpd %ymm2, %ymm1, %ymm1       # D_i
    vaddpd %ymm4, %ymm3, %ymm3       # north + south
    vsubpd %ymm2, %ymm3, %ymm3       # D_j
    vaddpd %ymm6, %ymm5, %ymm5       # a[k+1] + a[k-1]
    vsubpd %ymm2, %ymm5, %ymm5       # D_k
    vaddpd %ymm3, %ymm1, %ymm1       # D_i + D_j
    vaddpd %ymm5, %ymm1, %ymm1       # + D_k
    vmulpd %ymm12, %ymm1, %ymm1      # 0.125 * sum
    vaddpd %ymm0, %ymm1, %ymm1       # + center
    vmovupd %ymm1, (%r9,%rax,8)      # store interior k..k+3

    addq  $4, %rax
    jmp   .Lvec

.Lscalar:
    cmpq  8(%rsp), %rax              # while k <= inter
    jg    .Lrowdone
    vmovsd (%r8,%rax,8),  %xmm0
    vmovsd (%r10,%rax,8), %xmm1
    vmovsd (%r11,%rax,8), %xmm2
    vmovsd (%rdx,%rax,8), %xmm3
    vmovsd (%rsi,%rax,8), %xmm4
    vmovsd 8(%r8,%rax,8), %xmm5
    vmovsd -8(%r8,%rax,8), %xmm6

    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm13, %xmm0, %xmm2      # 2*center
    vsubsd %xmm2, %xmm1, %xmm1       # D_i
    vaddsd %xmm4, %xmm3, %xmm3
    vsubsd %xmm2, %xmm3, %xmm3       # D_j
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm2, %xmm5, %xmm5       # D_k
    vaddsd %xmm3, %xmm1, %xmm1
    vaddsd %xmm5, %xmm1, %xmm1
    vmulsd %xmm12, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%r9,%rax,8)

    incq  %rax
    jmp   .Lscalar

.Lrowdone:
    addq  %r15, %r8
    cmpq  %rcx, %r8
    jb    .Lrow                      # next interior row (j = 2 .. n-2)

    # skip boundary rows j = n-1 and next plane's j = 0
    leaq  (%r8,%r15,2), %r8
    movq  16(%rsp), %rax
    cmpq  %rax, %r8
    jle   .Lplane                    # next interior plane while r8 <= last row

    xchg  %r13, %r14                 # swap src/dst for the second half-step
    decq  24(%rsp)
    jg    .Lpass                     # sweep 2 of this timestep

    # r13/r14 are back to their original roles (A/B) after two swaps
    decq  %r12
    jg    .Lstep

.Ldone:
    vzeroupper
    addq  $32, %rsp
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lc2:
    .double 2.0
