# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep:
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# (pass 2 reads the B values just written in pass 1; boundary
#  elements 0 and n-1 are never written in either pass.)
#
# Each pass walks the interior elements one at a time using a base
# pointer positioned at element 1 and stops at the pointer for
# element n-1. All addressing is relative to the precomputed base
# pointer, so no per-iteration context lookups are needed.

    .text
    .section .rodata
    .p2align 3
.LC0:
    .double 3.0

    .text
    .globl  jacobi1d
    .p2align 4

jacobi1d:
    vmovsd      .LC0(%rip), %xmm1        # xmm1 = 3.0 (scalar divide)
    vbroadcastsd .LC0(%rip), %ymm3       # ymm3 = 3.0 broadcast (vector divide)
    mov         %rdi, %r8                # r8 = timestep counter
    jmp         .Lp2

.Lp1s:                                   # pass 1 scalar element loop top
.Lp2:                                    # ===== pass 1: A -> B =====
    mov         %rdx, %rax               # rax = &A[0]
    add         $8,  %rax                # rax = &A[1]   (first interior)
    mov         %rdx, %r10
    mov         8(%rsi), %r10            # r10 = &A[n-1] (last interior)
    add         $8,  %r10                # stop when rax reaches &A[n-1]
.Lp1_loop:
    vmovsd      -8(%rdx,%rax), %xmm0     # A[i]
    vaddsd      (%rdx,%rax),  %xmm0, %xmm0   # + A[i+1]
    vaddsd      8(%rdx,%rax), %xmm0, %xmm0   # + A[i+2]
    vdivsd      %xmm1, %xmm0, %xmm0      # / 3.0
    vmovsd      %xmm0, (%rcx,%rax)       # B[i+1] where i = (rsp - A_base)/8 - 1
    add         $8, %rax
    cmp         %r10, %rax
    jb          .Lp1s

.Lp3:                                    # ===== pass 2: B -> A =====
    mov         %rcx, %rax               # rax = &B[0]
    add         $8,  %rax                # rax = &B[1]
    mov         8(%rsi), %r10            # r10 = &B[n-1]
    add         $8,  %r10
.Lp3_loop:
    vmovsd      -8(%rcx,%rax), %xmm0     # B[i]
    vaddsd      (%rcx,%rax),  %xmm0, %xmm0   # + B[i+1]
    vaddsd      8(%rcx,%rax), %xmm0, %xmm0   # + B[i+2]
    vdivsd      %xmm1, %xmm0, %xmm0      # / 3.0
    vmovsd      %xmm0, (%rdx,%rax)       # A[i+1]
    add         $8, %rax
    cmp         %r10, %rax
    jb          .Lp3_loop

.Ldone:
    dec         %r8
    jne         .Lp2
    vzeroupper
    ret
