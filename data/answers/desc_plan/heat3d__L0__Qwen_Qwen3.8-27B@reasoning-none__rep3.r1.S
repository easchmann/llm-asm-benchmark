# heat3d - x86-64 AVX implementation
# GNU assembler, AT&T syntax, x86-64 Linux, System V

    .text
    .globl heat3d
    .type heat3d, @function

# Alignment for 256-bit operations
    .p2align 6

heat3d:
    # Prologue
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate stack for ymm6-ymm15 (10 * 32 = 320 bytes) + alignment
    subq    $328, %rsp

    # Save callee-saved YMM registers
    movdqu  %ymm6,  0(%rsp)
    movdqu  %ymm7,  32(%rsp)
    movdqu  %ymm8,  64(%rsp)
    movdqu  %ymm9,  96(%rsp)
    movdqu  %ymm10, 128(%rsp)
    movdqu  %ymm11, 160(%rsp)
    movdqu  %ymm12, 192(%rsp)
    movdqu  %ymm13, 224(%rsp)
    movdqu  %ymm14, 256(%rsp)
    movdqu  %ymm15, 288(%rsp)

    # Save arguments
    movq    %rsi, %r14          # n
    movq    %rdx, %r12          # A
    movq    %rcx, %r13          # B
    # %rdi = tsteps

    # Check if we need to do anything
    testq   %rdi, %rdi
    jle     .Ldone

    # Compute constants
    # %rbx = n * 8 (j-stride in bytes)
    movq    %r14, %rbx
    shlq    $3, %rbx

    # %rbp = n * n * 8 (i-stride in bytes)
    movq    %r14, %rax
    imulq   %rbx, %rax
    movq    %rax, %rbp

    # base_offset = (n*n + n + 1) * 8 = n^2*8 + n*8 + 8 = rbp + rbx + 8
    movq    %rbp, %r15
    addq    %rbx, %r15
    addq    $8, %r15

    # %r8 = n - 2 (number of interior elements in each dimension)
    movq    %r14, %r8
    subq    $2, %r8

    # Load constant 0.125
    movsd   .LC0, %xmm8
    movlpd  %xmm8, %xmm8
    movhpd  %xmm8, %xmm8    # Broadcast to all 4 lanes: ymm8 = [0.125, 0.125, 0.125, 0.125]

    # Also load 6.0
    movsd   .LC1, %xmm9
    movlpd  %xmm9, %xmm9
    movhpd  %xmm9, %xmm9    # ymm9 = [6.0, 6.0, 6.0, 6.0]

.Louter_loop:
    # -------------------------------------------------------
    # First half: B = f(A)
    # -------------------------------------------------------
    # Set base pointers to (i=1, j=1, k=1)
    leaq    (%r12, %r15), %r10    # %r10 = A + base_offset
    leaq    (%r13, %r15), %r11    # %r11 = B + base_offset

    # i loop: n-2 iterations
    movq    %r8, %r9               # i counter

.Li_loop_B:
    movq    %r10, %rax             # %rax = current A pointer (i, j=1, k=1)
    movq    %r11, %rcx             # %rcx = current B pointer (i, j=1, k=1)

    # j loop: n-2 iterations
    movq    %r8, %r10              # j counter

.Lj_loop_B:
    # Vector part: process 4 at a time
    # Compute number of full vectors
    movq    %r8, %rdx              # L = n-2
    shrq    $2, %rdx               # kvec = (n-2) / 4

    testq   %rdx, %rdx
    jle     .Ltail_B

.Lvec_loop_B:
    # Load 7 vectors from A (source)
    # %rax points to A[i][j][k] where k is the start of this chunk
    movdqu  (%rax), %ymm0          # center
    leaq    (%rax, %rbx, -1), %rdx   # A[i-1][j][k]
    movdqu  (%rdx), %ymm1
    leaq    (%rax, %rbx, 1), %rdx    # A[i+1][j][k]
    movdqu  (%rdx), %ymm2
    leaq    (%rax, %rbp, -1), %rdx   # A[i][j-1][k]
    movdqu  (%rdx), %ymm3
    leaq    (%rax, %rbp, 1), %rdx    # A[i][j+1][k]
    movdqu  (%rdx), %ymm4
    leaq    (%rax, -8), %rdx         # A[i][j][k-1]
    movdqu  (%rdx), %ymm5
    leaq    (%rax, 8), %rdx          # A[i][j][k+1]
    movdqu  (%rdx), %ymm6

    # Compute:
    # sum = (ymm1 + ymm2) + (ymm3 + ymm4) + (ymm5 + ymm6)
    # result = center + 0.125 * (sum - 6.0 * center)
    addpd   %ymm2, %ymm1
    addpd   %ymm4, %ymm3
    addpd   %ymm6, %ymm5
    addpd   %ymm3, %ymm1
    addpd   %ymm5, %ymm1

    # sum - 6.0 * center
    mulpd   %ymm9, %ymm0             # 6.0 * center
    subpd   %ymm0, %ymm1             # sum - 6.0*center

    # 0.125 * (sum - 6.0*center)
    mulpd   %ymm8, %ymm1

    # center + result
    addpd   %ymm0, %ymm1             # Wait, ymm0 was overwritten by mulpd
    # Oops, need to save center or recompute. Let's reload center.
    movdqu  (%rax), %ymm0
    addpd   %ymm0, %ymm1

    # Store to B
    movdqu  %ymm1, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_B

.Ltail_B:
    # Scalar tail
    movq    %r8, %rdx
    andq    $3, %rdx                 # ktail = (n-2) % 4
    testq   %rdx, %rdx
    jle     .Lend_k_B

.Ltail_loop_B:
    movsd   (%rax), %xmm0
    leaq    (%rax, %rbx, -1), %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax, %rbx, 1), %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax, %rbp, -1), %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax, %rbp, 1), %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax, -8), %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax, 8), %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    # sum - 6.0 * center
    mulsd   .LC1, %xmm0              # 6.0 * center
    subsd   %xmm0, %xmm1

    # 0.125 * (sum - 6.0*center)
    mulsd   .LC0, %xmm1

    # center + result
    movsd   (%rax), %xmm0
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_B

.Lend_k_B:
    # Advance j pointers
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_B

    # Advance i pointers
    # Move from (i, j=n-2) to (i+1, j=1)
    # We need to add (n2_8 - (n-2)*n8) = 2*n8
    # rbp = n2_8, rbx = n8
    # diff = rbp - (n-2)*rbx
    # Let's just compute the new base directly or use a simpler approach.
    # Actually, we can just recompute the base for the next i if we keep track.
    # But we are incrementing rax/rcx manually.
    # From (i, n-2, 1) to (i+1, 1, 1):
    # offset_diff = (i+1)*n^2 + 1*n + 1 - (i*n^2 + (n-2)*n + 1)
    #            = n^2 + n - n^2 + 2n
    #            = 3n
    # So we add 3*n*8 = 3*rbx
    # Wait, we already added (n-2)*rbx in the j loop? No, we added rbx in the j loop increment.
    # The j loop runs n-2 times. Each time we add rbx.
    # So after the j loop, rax = base_i1 + (n-2)*rbx.
    # We want base_i2 = base_i1 + n2_8.
    # So we need to add n2_8 - (n-2)*rbx.
    # n2_8 = n * rbx.
    # n * rbx - (n-2) * rbx = 2 * rbx.
    # So we add 2 * rbx.

    leaq    (%rbx, 2), %rdx
    addq    %rdx, %rax
    addq    %rdx, %rcx

    # Update base pointers for next i
    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_B

    # -------------------------------------------------------
    # Second half: A = f(B)
    # -------------------------------------------------------
    leaq    (%r12, %r15), %r10    # A base (dest)
    leaq    (%r13, %r15), %r11    # B base (src)

    movq    %r8, %r9               # i counter

.Li_loop_A:
    movq    %r11, %rax             # %rax = current B pointer (source)
    movq    %r10, %rcx             # %rcx = current A pointer (dest)

    movq    %r8, %r10              # j counter

.Lj_loop_A:
    movq    %r8, %rdx
    shrq    $2, %rdx

    testq   %rdx, %rdx
    jle     .Ltail_A

.Lvec_loop_A:
    movdqu  (%rax), %ymm0
    leaq    (%rax, %rbx, -1), %rdx
    movdqu  (%rdx), %ymm1
    leaq    (%rax, %rbx, 1), %rdx
    movdqu  (%rdx), %ymm2
    leaq    (%rax, %rbp, -1), %rdx
    movdqu  (%rdx), %ymm3
    leaq    (%rax, %rbp, 1), %rdx
    movdqu  (%rdx), %ymm4
    leaq    (%rax, -8), %rdx
    movdqu  (%rdx), %ymm5
    leaq    (%rax, 8), %rdx
    movdqu  (%rdx), %ymm6

    addpd   %ymm2, %ymm1
    addpd   %ymm4, %ymm3
    addpd   %ymm6, %ymm5
    addpd   %ymm3, %ymm1
    addpd   %ymm5, %ymm1

    mulpd   %ymm9, %ymm0
    subpd   %ymm0, %ymm1

    movdqu  (%rax), %ymm0
    mulpd   %ymm8, %ymm1
    addpd   %ymm0, %ymm1

    movdqu  %ymm1, (%rcx)

    addq    $32, %rax
    addq    $32, %rcx
    decq    %rdx
    jne     .Lvec_loop_A

.Ltail_A:
    movq    %r8, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jle     .Lend_k_A

.Ltail_loop_A:
    movsd   (%rax), %xmm0
    leaq    (%rax, %rbx, -1), %rdx
    movsd   (%rdx), %xmm1
    leaq    (%rax, %rbx, 1), %rdx
    movsd   (%rdx), %xmm2
    leaq    (%rax, %rbp, -1), %rdx
    movsd   (%rdx), %xmm3
    leaq    (%rax, %rbp, 1), %rdx
    movsd   (%rdx), %xmm4
    leaq    (%rax, -8), %rdx
    movsd   (%rdx), %xmm5
    leaq    (%rax, 8), %rdx
    movsd   (%rdx), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm4, %xmm3
    addsd   %xmm6, %xmm5
    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1

    movsd   (%rax), %xmm0
    mulsd   .LC1, %xmm0
    subsd   %xmm0, %xmm1

    mulsd   .LC0, %xmm1
    addsd   %xmm0, %xmm1

    movsd   %xmm1, (%rcx)

    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jne     .Ltail_loop_A

.Lend_k_A:
    addq    %rbx, %rax
    addq    %rbx, %rcx
    decq    %r10
    jne     .Lj_loop_A

    leaq    (%rbx, 2), %rdx
    addq    %rdx, %rax
    addq    %rdx, %rcx

    addq    %rdx, %r10
    addq    %rdx, %r11

    decq    %r9
    jne     .Li_loop_A

    # Decrement tsteps
    decq    %rdi
    jne     .Louter_loop

.Ldone:
    # Epilogue
    movdqu  0(%rsp), %ymm6
    movdqu  32(%rsp), %ymm7
    movdqu  64(%rsp), %ymm8
    movdqu  96(%rsp), %ymm9
    movdqu  128(%rsp), %ymm10
    movdqu  160(%rsp), %ymm11
    movdqu  192(%rsp), %ymm12
    movdqu  224(%rsp), %ymm13
    movdqu  256(%rsp), %ymm14
    movdqu  288(%rsp), %ymm15

    addq    $328, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .rodata
    .p2align 3
.LC0:
    .double 0.125
.LC1:
    .double 6.0

    .size heat3d, .-heat3d
