# jacobi1d — x86-64, GNU assembler, AT&T syntax, System V ABI
#
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Per timestep, two strictly sequential passes (must not be fused):
#   pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i = 1 .. n-2
#   pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i = 1 .. n-2
#
# Vector strategy: AVX (256-bit double precision is AVX, not AVX2; no AVX-512).
# 4 doubles per vector iteration; scalar remainder loop handles M & 3 leftovers.
# All vector accesses are unaligned (vmovupd); all scalar accesses use vmovsd.
#
# Register map (leaf function, only caller-saved registers used, no stack frame):
#   rdi : tsteps (outer loop counter, decremented per timestep)
#   rdx : pointer to A
#   rcx : pointer to B
#   rsi : 8*(n-1)   — exclusive byte bound of the scalar remainder loop
#   r9  : 32*V + 8  — exclusive byte bound of the vector loop (V = (n-2)>>2);
#                     also the starting byte offset of the scalar remainder loop
#   r8  : current byte offset of i (r8 = 8*i)
#   ymm0-ymm2 : shifted vector loads
#   ymm3      : accumulator
#   ymm4      : broadcast of 1/3 (low xmm lane used by vmulsd in scalar loop)

    .text
    .globl jacobi1d
    .type  jacobi1d, @function

jacobi1d:
    # Defensive guard: tsteps <= 0 -> return immediately (guaranteed >= 1).
    testq %rdi, %rdi
    jle .Ldone

    # Derived constants (computed once; n >= 3 guaranteed, but guarded anyway).
    leaq -2(%rsi), %rax         # rax = M = n - 2 (interior element count)
    shrq $2, %rax               # rax = V = M >> 2 (full 4-element AVX blocks)
    shlq $5, %rax               # rax = 32*V
    leaq 8(%rax), %r9           # r9  = 32*V + 8  (exclusive vector-loop bound;
                                #                  also the scalar loop's start)
    leaq -8(,%rsi,8), %rsi      # rsi = 8*n - 8   (exclusive scalar-loop bound)

    # Load broadcast constant 1/3 into ymm4 (never clobbered afterwards).
    vbroadcastsd .Lc_third(%rip), %ymm4

.Ltimestep:
    # ----------------------------- PASS 1: A -> B -----------------------------
    # i = 1 .. min(4V, n-2) handled by vector loop; offsets r8 = 8*i in [8, r9)
    movq $8, %r8
.Lp1_vec:
    cmpq %r9, %r8
    jae .Lp1_scalar
    vmovupd -8(%rdx,%r8), %ymm0     # A[i-1 .. i+2]
    vmovupd  (%rdx,%r8), %ymm1      # A[i   .. i+3]
    vmovupd  8(%rdx,%r8), %ymm2     # A[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm3
    vmulpd   %ymm4, %ymm3, %ymm3    # * (1/3)
    vmovupd  %ymm3, (%rcx,%r8)      # B[i .. i+3]
    addq     $32, %r8
    jmp .Lp1_vec

    # Scalar remainder: i = 4V+1 .. n-2, offsets r8 in [r9, rsi)
.Lp1_scalar:
    cmpq %rsi, %r8
    jae .Lp2_vec
    vmovsd -8(%rdx,%r8), %xmm1      # A[i-1]
    vmovsd  (%rdx,%r8), %xmm0       # A[i]
    vmovsd  8(%rdx,%r8), %xmm2      # A[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0     # * (1/3)
    vmovsd  %xmm0, (%rcx,%r8)       # B[i]
    addq    $8, %r8
    jmp .Lp1_scalar

    # ----------------------------- PASS 2: B -> A -----------------------------
    # Identical structure with the roles of rdx (A) and rcx (B) exchanged.
    # Reads may touch B[n-1] / B[0], which are never-written boundary values.
    movq $8, %r8
.Lp2_vec:
    cmpq %r9, %r8
    jae .Lp2_scalar
    vmovupd -8(%rcx,%r8), %ymm0     # B[i-1 .. i+2]
    vmovupd  (%rcx,%r8), %ymm1      # B[i   .. i+3]
    vmovupd  8(%rcx,%r8), %ymm2     # B[i+1 .. i+4]
    vaddpd   %ymm1, %ymm0, %ymm3
    vaddpd   %ymm2, %ymm3, %ymm3
    vmulpd   %ymm4, %ymm3, %ymm3    # * (1/3)
    vmovupd  %ymm3, (%rdx,%r8)      # A[i .. i+3]
    addq     $32, %r8
    jmp .Lp2_vec

    # Scalar remainder: offsets r8 in [r9, rsi)
.Lp2_scalar:
    cmpq %rsi, %r8
    jae .Ltimestep_end
    vmovsd -8(%rcx,%r8), %xmm1      # B[i-1]
    vmovsd  (%rcx,%r8), %xmm0       # B[i]
    vmovsd  8(%rcx,%r8), %xmm2      # B[i+1]
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0     # * (1/3)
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

    # Nearest double to 1/3, given directly as its bit pattern
    # (0x3FD5555555555556); gas cannot evaluate the floating-point
    # expression "1.0/3.0", so the value is encoded explicitly.
    .section .rodata
    .align 8
.Lc_third:
    .quad 0x3FD5555555555556
