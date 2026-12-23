# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep:
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for 1 <= i <= n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for 1 <= i <= n-2
# Pass 2 reads the B values written in pass 1. Elements 0 and n-1
# of both arrays are never written.
#
# Both passes are identical in structure, so the loop body is shared
# and the source/destination pointers are swapped with xchg between
# passes. The vector loop handles groups of 4 elements (AVX2, unaligned
# loads/stores since neither alignment nor n is known), a scalar tail
# handles the remaining 0-3 elements. Interior index i runs from 1 to
# n-2; the vector loop condition is i < n-4 (so that i+3 <= n-2).

    .text
    .section .rodata
    .p2align 3
.LC0:
    .double 3.0

    .text
    .globl  jacobi1d
    .p2align 4
jacobi1d:
    push        %r12
    push        %r13
    vmovsd      .LC0(%rip), %xmm1        # xmm1 = 3.0 (scalar divide)
    vbroadcastsd .LC0(%rip), %ymm4       # ymm4 = {3.0 x4} (vector divide)
    mov         %rdi, %r13               # r13 = timestep counter
    mov         %rsi, %r12
    lea         -1(%r12), %r12           # r12 = n-1 : scalar loop bound (i < n-1)
    lea         -3(%r12), %r10           # r10 = n-4 : vector loop bound (i < n-4)

.Ltimestep:
    mov         $1, %rax                 # rax = i = first interior index

.Lvec:
    cmp         %r10, %rax
    jae         .Lscalar                 # no room for a full 4-lane group

.Lvec_loop:
    lea         (%rdx,%rax,8), %r11      # r11 = &src[i]
    vmovupd     -8(%r11), %ymm0          # src[i-1 .. i+2]
    vmovupd     0(%r11),  %ymm1          # src[i .. i+3]
    vmovupd     8(%r11),  %ymm2          # src[i+1 .. i+4]
    vaddpd      %ymm0, %ymm1, %ymm1      # (src[i-1] + src[i]) per lane
    vaddpd      %ymm2, %ymm1, %ymm1      # + src[i+1] per lane
    vdivpd      %ymm4, %ymm1, %ymm1      # / 3.0
    vmovupd     %ymm1, (%rcx,%rax,8)     # dst[i .. i+3]
    add         $4, %rax
    cmp         %r10, %rax
    jb          .Lvec_loop

.Lscalar:
    cmp         %r12, %rax
    jae         .Lendpass                # tail already empty

.Lscalar_loop:
    vmovsd      (%rdx,%rax,8), %xmm0     # src[i]
    vaddsd      -8(%rdx,%rax,8), %xmm0, %xmm0   # + src[i-1]
    vaddsd      8(%rdx,%rax,8), %xmm0, %xmm0    # + src[i+1]
    vdivsd      %xmm1, %xmm0, %xmm0      # / 3.0
    vmovsd      %xmm0, (%rcx,%rax,8)     # dst[i]
    add         $1, %rax
    cmp         %r12, %rax
    jb          .Lscalar_loop

.Lendpass:
    xchg        %rdx, %rcx               # swap src/dst for the second pass,
                                         # and swap back before the next timestep
    dec         %r13
    jnz         .Ltimestep

    vzeroupper
    pop         %r13
    pop         %r12
    ret
