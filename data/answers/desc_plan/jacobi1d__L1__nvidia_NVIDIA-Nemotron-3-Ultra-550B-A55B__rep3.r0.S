.section .rodata
.align 32
.LC_inv3:
    .double 0.33333333333333331   # 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # ------------------------------------------------------------
    # Argument copy (System V AMD64 ABI):
    #   RDI = tsteps, RSI = n, RDX = A, RCX = B
    # ------------------------------------------------------------
    movq    %rdi, %rbx        # tsteps  (callee-saved)
    movq    %rsi, %r12        # n       (callee-saved)
    movq    %rdx, %r13        # A       (callee-saved)
    movq    %rcx, %r14        # B       (callee-saved)

    # ------------------------------------------------------------
    # Precompute loop limits (independent of tsteps)
    #   R10 = n - 5   (last i for vector loop)
    #   R11 = n - 2   (last i for scalar loop)
    # ------------------------------------------------------------
    movq    %r12, %r10
    subq    $5, %r10
    movq    %r12, %r11
    subq    $2, %r11

    # ------------------------------------------------------------
    # Broadcast 1/3 into YMM15 (all 4 lanes)
    # ------------------------------------------------------------
    vbroadcastsd .LC_inv3(%rip), %ymm15

    # ------------------------------------------------------------
    # Outer loop over tsteps
    # ------------------------------------------------------------
    testq   %rbx, %rbx
    jle     .Lend_outer

.Louter_loop:
    # ============================================================
    # Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
    #   src = A (R13), dst = B (R14)
    # ============================================================
    movq    %r13, %r8         # src = A
    movq    %r14, %r9         # dst = B
    movq    $1, %rax          # i = 1

    # ---- Vector loop (4 elements per iteration) ----
    cmpq    %r10, %rax
    jg      .Lvec_done1
.Lvec_loop1:
    vmovupd (%r8,%rax,8), %ymm1           # src[i]   .. src[i+3]
    vmovupd -8(%r8,%rax,8), %ymm0         # src[i-1] .. src[i+2]
    vmovupd 8(%r8,%rax,8), %ymm2          # src[i+1] .. src[i+4]
    vaddpd  %ymm1, %ymm0, %ymm0           # ymm0 = src[i-1]+src[i]
    vaddpd  %ymm2, %ymm0, %ymm0           # ymm0 = sum of three
    vmulpd  %ymm15, %ymm0, %ymm0          # ymm0 *= 1/3
    vmovupd %ymm0, (%r9,%rax,8)           # dst[i] .. dst[i+3]
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .Lvec_loop1
.Lvec_done1:

    # ---- Scalar remainder loop ----
.Lscalar_loop1:
    cmpq    %r11, %rax
    jg      .Lscalar_done1
    movsd   -8(%r8,%rax,8), %xmm0         # src[i-1]
    addsd   (%r8,%rax,8), %xmm0           # + src[i]
    addsd   8(%r8,%rax,8), %xmm0          # + src[i+1]
    mulsd   %xmm15, %xmm0                 # * 1/3
    movsd   %xmm0, (%r9,%rax,8)           # dst[i]
    incq    %rax
    jmp     .Lscalar_loop1
.Lscalar_done1:

    # ============================================================
    # Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
    #   src = B (R14), dst = A (R13)
    # ============================================================
    movq    %r14, %r8         # src = B
    movq    %r13, %r9         # dst = A
    movq    $1, %rax          # i = 1

    # ---- Vector loop ----
    cmpq    %r10, %rax
    jg      .Lvec_done2
.Lvec_loop2:
    vmovupd (%r8,%rax,8), %ymm1
    vmovupd -8(%r8,%rax,8), %ymm0
    vmovupd 8(%r8,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    %r10, %rax
    jle     .Lvec_loop2
.Lvec_done2:

    # ---- Scalar remainder loop ----
.Lscalar_loop2:
    cmpq    %r11, %rax
    jg      .Lscalar_done2
    movsd   -8(%r8,%rax,8), %xmm0
    addsd   (%r8,%rax,8), %xmm0
    addsd   8(%r8,%rax,8), %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%r9,%rax,8)
    incq    %rax
    jmp     .Lscalar_loop2
.Lscalar_done2:

    # --------------------------------------------------------
    # Decrement tsteps and repeat
    # --------------------------------------------------------
    decq    %rbx
    jne     .Louter_loop

.Lend_outer:
    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers
    # ------------------------------------------------------------
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
