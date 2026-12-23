.section .rodata
.align 8
.LC_inv3:
    .double 0.333333333333333314829616256247390992939472198486328125  # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp

    # Load 1/3 constant into YMM15 (broadcast to 4 lanes)
    vbroadcastsd .LC_inv3(%rip), %ymm15

    # RDI = tsteps, RSI = n, RDX = A, RCX = B
    testq   %rdi, %rdi
    jle     .Lend

.Louter_loop:
    # ---------------------------------------------------------
    # Sweep 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3  for i=1..n-2
    # src = A (RDX), dst = B (RCX)
    # ---------------------------------------------------------
    movq    %rdx, %r8       # %r8 = src (A)
    movq    %rcx, %r9       # %r9 = dst (B)

    # Vectorized loop for indices 1..n-2, step 4
    # Base index (element index) runs 0, 4, 8... <= n-6
    # Byte offset = base * 8
    cmpq    $6, %rsi
    jl      .Lvec_skip_1

    movq    %rsi, %r10
    subq    $6, %r10
    andq    $-4, %r10               # %r10 = limit_base (element index)
    leaq    (,%r10,8), %r11         # %r11 = limit_offset (bytes)
    xorq    %rax, %rax              # %rax = current base_offset (bytes)

.Lvec_loop_1:
    vmovupd (%r8, %rax), %ymm0          # src[base .. base+3]
    vmovupd 8(%r8, %rax), %ymm1         # src[base+1 .. base+4]
    vmovupd 16(%r8, %rax), %ymm2        # src[base+2 .. base+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0        # multiply by 1/3
    vmovupd %ymm0, 8(%r9, %rax)         # dst[base+1 .. base+4]
    addq    $32, %rax                   # next base (4 elements * 8 bytes)
    cmpq    %r11, %rax
    jle     .Lvec_loop_1

    # Scalar remainder loop
    leaq    5(%r10), %rax               # start index = limit_base + 5
    jmp     .Lscalar_entry_1

.Lvec_skip_1:
    movq    $1, %rax                    # start index = 1

.Lscalar_entry_1:
    movq    %rsi, %r10
    subq    $2, %r10                    # %r10 = n-2 (last index)
    cmpq    %r10, %rax
    jg      .Lsweep_done_1

.Lscalar_loop_1:
    vmovsd  -8(%r8, %rax, 8), %xmm0     # src[i-1]
    vaddsd  (%r8, %rax, 8), %xmm0, %xmm0  # + src[i]
    vaddsd  8(%r8, %rax, 8), %xmm0, %xmm0 # + src[i+1]
    vmulsd  .LC_inv3(%rip), %xmm0, %xmm0  # * 1/3
    vmovsd  %xmm0, (%r9, %rax, 8)       # dst[i]
    incq    %rax
    cmpq    %r10, %rax
    jle     .Lscalar_loop_1

.Lsweep_done_1:

    # ---------------------------------------------------------
    # Sweep 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3  for i=1..n-2
    # src = B (RCX), dst = A (RDX)
    # ---------------------------------------------------------
    movq    %rcx, %r8       # %r8 = src (B)
    movq    %rdx, %r9       # %r9 = dst (A)

    cmpq    $6, %rsi
    jl      .Lvec_skip_2

    movq    %rsi, %r10
    subq    $6, %r10
    andq    $-4, %r10
    leaq    (,%r10,8), %r11
    xorq    %rax, %rax

.Lvec_loop_2:
    vmovupd (%r8, %rax), %ymm0
    vmovupd 8(%r8, %rax), %ymm1
    vmovupd 16(%r8, %rax), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r9, %rax)
    addq    $32, %rax
    cmpq    %r11, %rax
    jle     .Lvec_loop_2

    leaq    5(%r10), %rax
    jmp     .Lscalar_entry_2

.Lvec_skip_2:
    movq    $1, %rax

.Lscalar_entry_2:
    movq    %rsi, %r10
    subq    $2, %r10
    cmpq    %r10, %rax
    jg      .Lsweep_done_2

.Lscalar_loop_2:
    vmovsd  -8(%r8, %rax, 8), %xmm0
    vaddsd  (%r8, %rax, 8), %xmm0, %xmm0
    vaddsd  8(%r8, %rax, 8), %xmm0, %xmm0
    vmulsd  .LC_inv3(%rip), %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rax, 8)
    incq    %rax
    cmpq    %r10, %rax
    jle     .Lscalar_loop_2

.Lsweep_done_2:

    # Next timestep
    decq    %rdi
    jnz     .Louter_loop

.Lend:
    vzeroupper
    popq    %rbp
    ret

.size jacobi1d, .-jacobi1d
