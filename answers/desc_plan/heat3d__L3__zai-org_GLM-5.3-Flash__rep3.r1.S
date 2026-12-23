# heat3d(long tsteps, long n, double *A, double *B)
#
# One timestep = forward sweep (read A, write B) + backward sweep (read B, write A).
# Each sweep computes, for every interior point (1<=i,j,k<=n-2):
#   dst = 0.125 * (sum of the 6 neighbours of src + 2*center of src)
# which is algebraically identical to src + 0.125*(three second differences).
# Boundary elements are never written.
#
# GNU assembler, AT&T syntax, x86-64 System V. AVX only (no AVX-512, no FMA).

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

    # r12 = row bytes = 8n, r13 = plane bytes = 8n*n
    movq  %rsi, %r12
    shlq  $3, %r12
    movq  %r12, %r13
    imulq %rsi, %r13

    # guard: n < 3 -> no interior points, nothing to do
    cmpq  $3, %rsi
    jl    .Ldone

    # ymm15 = 0.125 broadcast (its low xmm lane serves the scalar path too)
    vbroadcastsd .LC0(%rip), %ymm15

    # Each loop iteration below performs exactly ONE half-sweep (src->dst) and then
    # swaps the source/destination pointers. A full timestep is therefore two
    # consecutive iterations, so run the loop 2*tsteps times. After an even number
    # of iterations the pointers are back to their original roles.
    addq  %rdi, %rdi

.Ltime:
    # ---- sweep with src = rdx, dst = rcx ----
    # all row walkers start at interior row (i=1, j=1): byte offset planeBytes + rowBytes
    leaq  (%rdx,%r13), %rbx
    addq  %r12, %rbx          # rbx = src row (i,j), k=0
    leaq  (%rcx,%r13), %rbp
    addq  %r12, %rbp          # rbp = dst row (i,j), k=0
    movq  %rbx, %r14
    subq  %r13, %r14          # r14 = src row (i-1,j)
    movq  %rbx, %r15
    addq  %r13, %r15          # r15 = src row (i+1,j)
    movq  %rbx, %r8
    subq  %r12, %r8           # r8  = src row (i,j-1)
    movq  %rbx, %r9
    addq  %r12, %r9           # r9  = src row (i,j+1)

    # i counter = n-2 (stored in red zone; leaf function, no calls)
    movq  %rsi, %rax
    subq  $2, %rax
    movq  %rax, -8(%rsp)
.Lplane:
    # j counter = n-2
    movq  %rsi, %rax
    subq  $2, %rax
    movq  %rax, -16(%rsp)
.Lrow:
    # ---- process one row: k = 1 .. n-2 ----
    movq  %rsi, %rax
    subq  $2, %rax            # rax = top k index = n-2
    cmpq  $4, %rax
    jb    .Lrem

    # full 4-double blocks, iterating k downward; block covers k-3..k
.Lvec:
    vmovupd -32(%rbx,%rax,8), %ymm4   # k-1 neighbours of the block
    vmovupd -24(%rbx,%rax,8), %ymm6   # center values   k-3..k
    vmovupd -16(%rbx,%rax,8), %ymm5   # k+1 neighbours of the block
    vmovupd -24(%r14,%rax,8), %ymm0   # i-1 neighbours
    vmovupd -24(%r15,%rax,8), %ymm1   # i+1 neighbours
    vmovupd -24(%r8,%rax,8),  %ymm2   # j-1 neighbours
    vmovupd -24(%r9,%rax,8),  %ymm3   # j+1 neighbours
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm6, %ymm6       # 2*center
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, -24(%rbp,%rax,8)
    subq  $4, %rax
    cmpq  $4, %rax
    jae   .Lvec

.Lrem:
    testq %rax, %rax
    jz    .Lrowdone
    cmpq  $6, %rsi
    jb    .Lscalar

    # n >= 6: one fixed overlapped vector covering exactly k = 1..4
    # (elements rax+1..4 were already written with identical values by the
    #  last vector block; rewriting them is harmless)
    vmovupd 0(%rbx),  %ymm4   # k-1 nbrs for k=1..4 (elements 0..3)
    vmovupd 8(%rbx),  %ymm6   # centers  1..4
    vmovupd 16(%rbx), %ymm5   # k+1 nbrs for k=1..4 (elements 2..5)
    vmovupd 8(%r14),  %ymm0
    vmovupd 8(%r15),  %ymm1
    vmovupd 8(%r8),   %ymm2
    vmovupd 8(%r9),   %ymm3
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm6, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rbp)
    jmp   .Lrowdone

.Lscalar:
    # n = 3,4,5: rax = n-2 remaining elements, one at a time
    movq  $8, %r10            # byte offset of k=1
.Lsloop:
    vmovsd -8(%rbx,%r10), %xmm0   # k-1 neighbour
    vmovsd  (%rbx,%r10),  %xmm6   # center
    vmovsd 8(%rbx,%r10),  %xmm1   # k+1 neighbour
    vmovsd  (%r14,%r10),  %xmm2   # i-1 neighbour
    vmovsd  (%r15,%r10),  %xmm3   # i+1 neighbour
    vmovsd  (%r8,%r10),   %xmm4   # j-1 neighbour
    vmovsd  (%r9,%r10),   %xmm5   # j+1 neighbour
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0
    vaddsd  %xmm6, %xmm6, %xmm6   # 2*center
    vaddsd  %xmm6, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbp,%r10)
    addq  $8, %r10
    decq  %rax
    jnz   .Lsloop

.Lrowdone:
    # advance all six row walkers to the next row
    addq  %r12, %rbx
    addq  %r12, %rbp
    addq  %r12, %r14
    addq  %r12, %r15
    addq  %r12, %r8
    addq  %r12, %r9
    decq  -16(%rsp)
    jnz   .Lrow

    # walkers are now on row (i, n-1); move to row (i+1, 1) = +2 rows
    decq  -8(%rsp)
    jz    .Lsweepr
    leaq  (%rbx,%r12,2), %rbx
    leaq  (%rbp,%r12,2), %rbp
    leaq  (%r14,%r12,2), %r14
    leaq  (%r15,%r12,2), %r15
    leaq  (%r8,%r12,2),  %r8
    leaq  (%r9,%r12,2),  %r9
    jmp   .Lplane

.Lsweepr:
    # swap source/destination for the next half-sweep
    xchgq %rdx, %rcx
    decq  %rdi
    jnz   .Ltime

.Ldone:
    vzeroupper
    popq  %r15
    popq  %r14
    popq  %r13
    popq  %r12
    popq  %rbp
    popq  %rbx
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.LC0:
    .quad 0x3fc0000000000000      # 0.125
