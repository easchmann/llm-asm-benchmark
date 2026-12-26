# jacobi1d — x86-64, GNU assembler (AT&T syntax), System V ABI, Linux
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep, two strictly sequential passes (must NOT be fused):
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
# Elements 0 and n-1 of both arrays are fixed boundaries (read-only).
#
# Strategy: AVX (256-bit double precision — AVX1, no AVX-512).
# V = (n-2)>>2 full 4-double blocks per pass, then a scalar remainder loop
# for the (n-2) & 3 leftover elements. For output block B[i..i+3] the three
# unaligned loads at offsets r8-8 / r8 / r8+8 cover lanes
# {i-1..i+2}, {i..i+3}, {i+1..i+4}; summing lane-wise yields exactly the
# 3-point stencil in each lane. Division is done with vdivpd/vdivsd by a
# broadcast 3.0 so every element matches the C reference (a+b+c)/3.0.
#
# Register map (leaf function, caller-saved registers only, no frame):
#   rdi : tsteps (outer loop counter)
#   rdx : A      rcx : B
#   rsi : 8*(n-1)   — exclusive byte bound of the scalar remainder loop
#   r9  : 32*V + 8  — exclusive byte bound of the vector loop (V = (n-2)>>2)
#   r8  : current byte offset 8*i, reset to 8 at the start of EVERY inner loop
#   ymm0-ymm2 : shifted loads    ymm3 : accumulator    ymm4 : broadcast 3.0

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    # Defensive guard: tsteps <= 0 -> return immediately (guaranteed >= 1).
    testq %rdi, %rdi
    jle .Ldone

    # Derived constants (computed once; n >= 3 guaranteed).
    leaq -2(%rsi), %rax         # rax = M = n - 2   (interior element count)
    shrq $2, %rax               # rax = V = M >> 2  (full 4-double blocks)
    shlq $5, %rax               # rax = 32*V
    leaq 8(%rax), %r9           # r9  = 32*V + 8  (vector loop bound)
    leaq -8(,%rsi,8), %rsi      # rsi = 8*n - 8   (scalar loop bound)

    # Broadcast 3.0 into ymm4 (its low xmm lane serves the scalar loop).
    vbroadcastsd .Lc_three(%rip), %ymm4

.Ltimestep:
    # ----------------------------- PASS 1: A -> B -----------------------------
    # vector phase: r8 = 8*i; loop while r8 < r9  (block writes B[i..i+3],
    # last full block ends at 4V <= n-2; reads stay within A[0..n-1])
    movq $8, %r8
.Lp1_vec:
    cmpq %r9, %r8
    jae .Lp1_scalar
    vmovupd -8(%rdx,%r8), %ymm0     # A[i-1 .. i+2]
    vmovupd  (%rdx,%r8), %ymm1      # A[i   .. i+3]
    vmovupd  8(%rdx,%r8), %ymm2     # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm3
    vdivpd   %ymm4, %ymm3, %ymm3    # / 3.0
    vmovupd  %ymm3, (%rcx,%r8)      # B[i .. i+3]
    addq     $32, %r8
    jmp .Lp1_vec

    # scalar remainder: i = 4V+1 .. n-2 (runs 0..3 times), r8 in [r9, rsi)
.Lp1_scalar:
    cmpq %rsi, %r8
    jae .Lp2
    vmovsd -8(%rdx,%r8), %xmm1      # A[i-1]
    vmovsd  (%rdx,%r8), %xmm0       # A[i]
    vmovsd  8(%rdx,%r8), %xmm2      # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rcx,%r8)       # B[i]
    addq    $8, %r8
    jmp .Lp1_scalar

    # ----------------------------- PASS 2: B -> A -----------------------------
    # Identical structure with the roles of rdx (A) and rcx (B) exchanged.
    # Reads may touch B[0] / B[n-1]: fixed boundary values, never written.
    # NOTE: r8 must be reset here — pass 2 is entered by jump, and the
    # offset left over from pass 1 (r9 or rsi) would skip the whole pass.
.Lp2:
    movq $8, %r8
.Lp2_vec:
    cmpq %r9, %r8
    jae .Lp2_scalar
    vmovupd -8(%rcx,%r8), %ymm0     # B[i-1 .. i+2]
    vmovupd  (%rcx,%r8), %ymm1      # B[i   .. i+3]
    vmovupd  8(%rcx,%r8), %ymm2     # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm3
    vdivpd   %ymm4, %ymm3, %ymm3    # / 3.0
    vmovupd  %ymm3, (%rdx,%r8)      # A[i .. i+3]
    addq     $32, %r8
    jmp .Lp2_vec

    # scalar remainder: r8 in [r9, rsi)
.Lp2_scalar:
    cmpq %rsi, %r8
    jae .Ltimestep_end
    vmovsd -8(%rcx,%r8), %xmm1      # B[i-1]
    vmovsd  (%rcx,%r8), %xmm0       # B[i]
    vmovsd  8(%rcx,%r8), %xmm2      # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vdivsd  %xmm4, %xmm0, %xmm0     # / 3.0
    vmovsd  %xmm0, (%rdx,%r8)       # A[i]
    addq    $8, %r8
    jmp .Lp2_scalar

.Ltimestep_end:
    decq %rdi
    jnz .Ltimestep

.Ldone:
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d

    # IEEE-754 double 3.0 (0x4008000000000000), used by vdivpd/vdivsd.
    .section .rodata
    .align 32
.Lc_three:
    .quad 0x4008000000000000
