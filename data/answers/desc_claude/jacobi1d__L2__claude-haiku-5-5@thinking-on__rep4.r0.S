    .text
    .globl jacobi1d
    .type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each time step is two sweeps: A->B, then B->A. Instead of copying,
# the source and destination pointers (rdx, rcx) are swapped after each
# sweep, and 2*tsteps sweeps are run, so the last sweep writes A.
# Division is by 3.0 (divpd/divsd), not multiplication by 1/3, so the
# results match "/ 3" exactly. The sum is evaluated as (left + center) + right.
#
# Registers:
#   rdi = remaining sweeps      rdx = src      rcx = dst
#   rax = current index i       r8  = n-2      r10 = n-3
#   xmm15 = {3.0, 3.0}

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone                  # tsteps <= 0: nothing to do
    cmpq    $3, %rsi
    jl      .Ldone                  # n < 3: no interior points

    movsd   .Lthree(%rip), %xmm15
    unpcklpd %xmm15, %xmm15         # broadcast 3.0 to both lanes

    leaq    -2(%rsi), %r8           # r8  = n-2 (last interior index)
    leaq    -3(%rsi), %r10          # r10 = n-3 (last valid start of a pair)
    addq    %rdi, %rdi              # sweeps = 2*tsteps

.Lsweep:
    movq    $1, %rax                # i = 1
    cmpq    %r10, %rax
    jg      .Ltail                  # fewer than two interior points left

    # Vector loop: computes i and i+1 together while i+1 <= n-2.
    # Lane 0 uses src[i-1], src[i], src[i+1].
    # Lane 1 uses src[i],   src[i+1], src[i+2].
.Lvec:
    movupd  -8(%rdx,%rax,8), %xmm0  # {src[i-1], src[i]}
    movupd    (%rdx,%rax,8), %xmm1  # {src[i],   src[i+1]}
    movupd   8(%rdx,%rax,8), %xmm2  # {src[i+1], src[i+2]}
    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    divpd   %xmm15, %xmm0
    movupd  %xmm0, (%rcx,%rax,8)
    addq    $2, %rax
    cmpq    %r10, %rax
    jle     .Lvec

    # Scalar tail: at most one interior point (i == n-2) remains.
.Ltail:
    cmpq    %r8, %rax
    jg      .Lsweep_end
    movsd   -8(%rdx,%rax,8), %xmm0
    addsd     (%rdx,%rax,8), %xmm0
    addsd    8(%rdx,%rax,8), %xmm0
    divsd   %xmm15, %xmm0
    movsd   %xmm0, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ltail

.Lsweep_end:
    xchgq   %rdx, %rcx              # swap src and dst for the next sweep
    decq    %rdi
    jnz     .Lsweep

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
