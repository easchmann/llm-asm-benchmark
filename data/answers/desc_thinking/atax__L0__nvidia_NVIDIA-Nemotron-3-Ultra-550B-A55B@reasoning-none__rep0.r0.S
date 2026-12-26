.globl atax
.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# RDI = m, RSI = n, RDX = A, RCX = x, R8 = y, R9 = tmp
# Stack: 32 bytes shadow space (System V AMD64 ABI doesn't require shadow space, but 16-byte stack alignment)
# We need 16-byte stack alignment before calls, but we don't call functions.
# We use AVX2 (YMM registers, 256-bit = 4 doubles).

.align 16
atax:
    # Prologue: save callee-saved registers we will use: RBX, RBP, R12, R13, R14, R15
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack is now 16-byte aligned (6 pushes * 8 = 48, 48 % 16 = 0? 48 % 16 = 0? 48 = 16*3. Yes aligned).
    # Actually RSP on entry is 8 mod 16 (return address pushed). 6 pushes -> 48 bytes. 8+48=56. 56%16=8. Misaligned.
    # Need one more push or subq $8, %rsp to align to 16 bytes for AVX local stack usage (not strictly needed if no stack spills of YMM, but good practice).
    subq    $8, %rsp            # Align stack to 16 bytes (RSP % 16 == 0)

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = x
    # r8 = y, r9 = tmp

    # 1. Initialize y[0..n-1] = 0.0
    # Use YMM registers to zero 4 doubles at a time.
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r8, %rdi           # rdi = y (dest)
    movq    %r13, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n / 4 (vector count)
    testq   %rcx, %rcx
    jz      .L_y_scalar_start
.L_y_vec_init:
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rcx
    jnz     .L_y_vec_init
.L_y_scalar_start:
    # Handle remainder n % 4
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_y_init_done
    movq    %r8, %rdi
    # Calculate start of remainder
    movq    %r13, %rax
    subq    %rcx, %rax
    leaq    (%rdi,%rax,8), %rdi
.L_y_scalar_init:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_y_scalar_init
.L_y_init_done:

    # 2. Outer loop over i (0 to m-1)
    xorq    %rax, %rax          # rax = i = 0
    testq   %r12, %r12
    jle     .L_outer_done       # Should not happen as m>=1

.L_outer_loop:
    # tmp[i] = 0.0 (accumulator for dot product)
    vxorpd  %ymm1, %ymm1, %ymm1         # ymm1 = tmp_i_accumulator (4 doubles, we only use first lane eventually, but keep vector for dot prod)
    # Actually for dot product A[i,:] * x[:], we need horizontal sum.
    # Better: use ymm1 as vector accumulator for 4 partial sums.
    
    # Pointers for row i
    movq    %r14, %rdi          # rdi = A
    leaq    (%rdi,%rax,8), %rdi # rdi = A + i*n*8? No, A is row major. Row i starts at A[i*n].
    # Need n in register. r13 = n.
    imulq   %r13, %rax          # rax = i * n (element offset)
    leaq    (%r14,%rax,8), %rdi # rdi = &A[i*n] (row start)
    movq    %r15, %rsi          # rsi = x
    
    # Inner loop j=0..n-1: tmp[i] += A[i*n+j] * x[j]
    # Vectorized by 4
    movq    %r13, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n/4
    testq   %rcx, %rcx
    jz      .L_dot_scalar
.L_dot_vec:
    vmovupd (%rdi), %ymm2       # load 4 A elements
    vmovupd (%rsi), %ymm3       # load 4 x elements
    vmulpd  %ymm3, %ymm2, %ymm2 # A * x
    vaddpd  %ymm2, %ymm1, %ymm1 # accumulate
    addq    $32, %rdi
    addq    $32, %rsi
    decq    %rcx
    jnz     .L_dot_vec
.L_dot_scalar:
    # Remainder n % 4
    movq    %r13, %rcx
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .L_dot_hsum
    movq    %r13, %rdx
    subq    %rcx, %rdx          # rdx = n - rem
    leaq    (%rdi,%rdx,8), %rdi
    leaq    (%rsi,%rdx,8), %rsi
.L_dot_scalar_loop:
    vmovsd  (%rdi), %xmm2
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1 # Add to low lane of ymm1
    addq    $8, %rdi
    addq    $8, %rsi
    decq    %rcx
    jnz     .L_dot_scalar_loop

.L_dot_hsum:
    # Horizontal sum of ymm1 (4 doubles) -> scalar in xmm1
    # ymm1 = [a3, a2, a1, a0]
    vextractf128 $1, %ymm1, %xmm2   # xmm2 = [a3, a2]
    vaddpd  %xmm2, %xmm1, %xmm1     # xmm1 = [a1+a3, a0+a2]
    vperm2f128  $1, %ymm1, %ymm1, %ymm2 # Not needed, work on xmm
    # Actually just use xmm1
    vhaddpd %xmm1, %xmm1, %xmm1     # xmm1 = [a0+a2+a1+a3, a0+a2+a1+a3] (haddpd adds adjacent pairs)
    # Result in low 64 bits of xmm1
    # Store to tmp[i]
    movq    %r9, %rdi           # rdi = tmp
    # Need original i. We have i in... we used rax for i*n. 
    # We lost i. Save i in a register.
    # Let's restructure: keep i in rbx.
    # ... Register pressure is high. 
    # Available: rbx, rbp, r10, r11 (caller saved). r10, r11 are volatile.
    # Let's use rbx for i.
    # Re-do register assignment:
    # r12=m, r13=n, r14=A, r15=x, r8=y, r9=tmp. 
    # rbx = i (loop counter)
    # rax, rcx, rdx, rsi, rdi, r10, r11 scratch.

    # I need to restart the register allocation logic in the code block below.
    # The generated code must be correct. I will write the final version with correct register allocation.

    # Let's write the complete correct assembly now.

