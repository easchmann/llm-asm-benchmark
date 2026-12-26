# jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V AMD64.
#
# Per timestep:
#   for i = 1 .. n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0
#   for i = 1 .. n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0
# Elements 0 and n-1 of both arrays are left untouched.
#
# The hot loop is vectorized with AVX (YMM, 4 doubles per iteration);
# the tail of the interior (m = n-2, m % 4 elements) uses scalar SSE/AVX
# instructions.  All loads/stores are unaligned since the caller gives no
# alignment guarantee.  The operation order per lane matches the C
# expression ((A[i-1] + A[i]) + A[i+1]) / 3.0, and division by 3.0 is
# used (not multiplication by the reciprocal) so the results are
# bit-identical to a plain scalar C implementation on the same hardware.

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function
jacobi1d:
    # %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    mov     %rdx, %rbx              # %rbx = A
    mov     %rcx, %r12              # %r12 = B
    mov     %rsi, %r13              # %r13 = n
    mov     %rdi, %r14              # %r14 = tsteps
    vmovupd .Lthree(%rip), %ymm8    # %ymm8 = {3.0, 3.0, 3.0, 3.0}

.Ltimestep:
    # ---------------------------------------------------------------
    # Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i = 1 .. n-2
    # ---------------------------------------------------------------
    lea     8(%rbx), %r8            # %r8  = &A[1]  (source)
    lea     8(%r12), %r9            # %r9  = &B[1]  (destination)
    mov     %r13, %rax
    sub     $2, %rax                # %rax = m = n-2 (number of interior elems)

    mov     %rax, %r10
    shr     $2, %r10                # full 4-lane vector iterations: m / 4
    mov     %rax, %rcx
    and     $3, %rcx                # scalar tail elements: m % 4

    test    %r10, %r10
    je      .Ltail1

.Lvec1:
    # Produces B[i..i+3] from A[i-1..i+4]:
    #   lane j out = (A[i-1+j] + A[i+j]) + A[i+j+1], then / 3.0
    vmovupd -8(%r8), %ymm0          # A[i-1 .. i+2]
    vmovupd (%r8),   %ymm1          # A[i   .. i+3]
    vmovupd 8(%r8),  %ymm2          # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)            # B[i .. i+3]
    add     $32, %r8
    add     $32, %r9
    dec     %r10
    jne     .Lvec1

.Ltail1:
    test    %rcx, %rcx
    je      .Lpass2

.Lscal1:
    vmovsd  -8(%r8), %xmm0          # A[i-1]
    vaddsd  (%r8),   %xmm0, %xmm0   # + A[i]
    vaddsd  8(%r8),  %xmm0, %xmm0   # + A[i+1]
    vdivsd  %xmm8,   %xmm0, %xmm0   # / 3.0
    vmovsd  %xmm0, (%r9)            # B[i]
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jne     .Lscal1

    # ---------------------------------------------------------------
    # Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i = 1 .. n-2
    # ---------------------------------------------------------------
.Lpass2:
    lea     8(%r12), %r8            # %r8  = &B[1]  (source)
    lea     8(%rbx), %r9            # %r9  = &A[1]  (destination)
    mov     %r13, %rax
    sub     $2, %rax                # m = n-2

    mov     %rax, %r10
    shr     $2, %r10
    mov     %rax, %rcx
    and     $3, %rcx

    test    %r10, %r10
    je      .Ltail2

.Lvec2:
    vmovupd -8(%r8), %ymm0          # B[i-1 .. i+2]
    vmovupd (%r8),   %ymm1          # B[i   .. i+3]
    vmovupd 8(%r8),  %ymm2          # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%r9)            # A[i .. i+3]
    add     $32, %r8
    add     $32, %r9
    dec     %r10
    jne     .Lvec2

.Ltail2:
    test    %rcx, %rcx
    je      .Lnext

.Lscal2:
    vmovsd  -8(%r8), %xmm0          # B[i-1]
    vaddsd  (%r8),   %xmm0, %xmm0   # + B[i]
    vaddsd  8(%r8),  %xmm0, %xmm0   # + B[i+1]
    vdivsd  %xmm8,   %xmm0, %xmm0   # / 3.0
    vmovsd  %xmm0, (%r9)            # A[i]
    add     $8, %r8
    add     $8, %r9
    dec     %rcx
    jne     .Lscal2

.Lnext:
    dec     %r14
    jne     .Ltimestep

    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.Lend_jacobi1d:
    .size   jacobi1d, .Lend_jacobi1d - jacobi1d

    .section .rodata
    .align  32
.Lthree:
    .quad   0x4008000000000000      # 3.0
    .quad   0x4008000000000000
    .quad   0x4008000000000000
    .quad   0x4008000000000000
