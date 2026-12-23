.section .rodata
.align 32
cst_0_125:
    .quad 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000, 0x3FC0000000000000
cst_2_0:
    .quad 0x4000000000000000, 0x4000000000000000, 0x4000000000000000, 0x4000000000000000

.text
.align 16
.globl heat3d
.type heat3d, @function
heat3d:
    # void heat3d(long tsteps, long n, double *A, double *B)
    # RDI = tsteps, RSI = n, RDX = A, RCX = B

    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack frame after pushes (RSP aligned to 16):
    # 0(%rsp)   = saved r15
    # 8(%rsp)   = saved r14
    # 16(%rsp)  = saved r13 (A_base)
    # 24(%rsp)  = saved r12 (B_base)
    # 32(%rsp)  = saved rbp
    # 40(%rsp)  = saved rbx
    # 48(%rsp)  = return address

    movq    %rdi, %r15        # r15 = tsteps
    movq    %rsi, %r14        # r14 = n
    movq    %rdx, %r13        # r13 = A base
    movq    %rcx, %r12        # r12 = B base

    # Precompute n^2 (elements per plane)
    movq    %r14, %rax
    imulq   %r14, %rax        # rax = n * n
    movq    %rax, %rbp        # rbp = n^2

    # Load constants into YMM registers
    vmovapd cst_0_125(%rip), %ymm15   # ymm15 = 0.125
    vmovapd cst_2_0(%rip),   %ymm14   # ymm14 = 2.0

.L_tsteps_loop:
    # ---------------------------------------------------------
    # Step 1: Compute B from A
    # ---------------------------------------------------------
    movq    $1, %rbx            # i = 1
.L_i_loop_B:
    cmpq    %r14, %rbx
    jge     .L_i_loop_B_end     # if i >= n, exit
    leaq    -1(%r14), %rax
    cmpq    %rbx, %rax
    jle     .L_i_loop_B_end     # if i >= n-1, exit

    # Reload base pointers from stack (callee-saved slots)
    movq    16(%rsp), %r13      # A_base
    movq    24(%rsp), %r12      # B_base

    # Precompute base offset for this i-plane: i * n^2
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n^2
    leaq    (%r13,%rax,8), %r10 # r10 = &A[i][0][0] (A_row_base)
    leaq    (%r12,%rax,8), %r11 # r11 = &B[i][0][0] (B_row_base)

    movq    $1, %rdi            # j = 1
.L_j_loop_B:
    cmpq    %r14, %rdi
    jge     .L_j_loop_B_end
    leaq    -1(%r14), %rax
    cmpq    %rdi, %rax
    jle     .L_j_loop_B_end

    # Precompute row offset: j * n
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = j * n
    leaq    (%r10,%rax,8), %r10 # r10 = &A[i][j][0] (update A_row_base to row)
    leaq    (%r11,%rax,8), %r11 # r11 = &B[i][j][0] (update B_row_base to row)

    # Precompute strides in bytes
    movq    %r14, %rdx
    shlq    $3, %rdx            # rdx = n * 8 (j-stride bytes)
    movq    %rbp, %rsi
    shlq    $3, %rsi            # rsi = n^2 * 8 (i-stride bytes)

    # Compute negative strides for neighbor addressing
    movq    %rdx, %r9
    negq    %r9                 # r9 = -j_stride
    movq    %rsi, %r8
    negq    %r8                 # r8 = -i_stride

    # Vector loop limit: k <= n-4
    leaq    -4(%r14), %rcx      # rcx = n - 4
    movq    $1, %rax            # k = 1

.L_k_loop_B_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_B_scalar  # if k > n-4, goto scalar

    # r10 = &A[i][j][0], r11 = &B[i][j][0]
    # rax = k
    # Compute center address in r12 (scratch)
    leaq    (%r10,%rax,8), %r12 # r12 = &A[i][j][k]

    # Load 4 doubles (256-bit) for center and 6 neighbors
    vmovupd (%r12), %ymm0               # center
    vmovupd -8(%r12), %ymm1             # k-1
    vmovupd 8(%r12), %ymm2              # k+1
    vmovupd (%r12,%rdx), %ymm3          # j+1
    vmovupd (%r12,%r9), %ymm4           # j-1
    vmovupd (%r12,%rsi), %ymm5          # i+1
    vmovupd (%r12,%r8), %ymm6           # i-1

    # Compute Laplacian * 0.125
    # ymm0 = center
    vaddpd  %ymm1, %ymm2, %ymm7         # ymm7 = k-1 + k+1
    vsubpd  %ymm0, %ymm0, %ymm1         # ymm1 = 0
    vaddpd  %ymm0, %ymm0, %ymm1         # ymm1 = 2*center (reuse ymm1)
    vsubpd  %ymm1, %ymm7, %ymm7         # ymm7 = k-1 - 2c + k+1
    vmulpd  %ymm15, %ymm7, %ymm7        # ymm7 *= 0.125

    vaddpd  %ymm3, %ymm4, %ymm1         # ymm1 = j-1 + j+1
    vsubpd  %ymm0, %ymm0, %ymm2         # ymm2 = 0
    vaddpd  %ymm0, %ymm0, %ymm2         # ymm2 = 2*center
    vsubpd  %ymm2, %ymm1, %ymm1         # ymm1 = j-1 - 2c + j+1
    vmulpd  %ymm15, %ymm1, %ymm1        # ymm1 *= 0.125

    vaddpd  %ymm5, %ymm6, %ymm2         # ymm2 = i-1 + i+1
    vsubpd  %ymm0, %ymm0, %ymm3         # ymm3 = 0
    vaddpd  %ymm0, %ymm0, %ymm3         # ymm3 = 2*center
    vsubpd  %ymm3, %ymm2, %ymm2         # ymm2 = i-1 - 2c + i+1
    vmulpd  %ymm15, %ymm2, %ymm2        # ymm2 *= 0.125

    vaddpd  %ymm7, %ymm1, %ymm7         # sum k and j contributions
    vaddpd  %ymm7, %ymm2, %ymm7         # sum i contribution
    vaddpd  %ymm0, %ymm7, %ymm0         # B = center + sum

    # Store to B
    vmovupd %ymm0, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_k_loop_B_vec

.L_k_loop_B_scalar:
    # Scalar cleanup for k = n-3, n-2
    leaq    -2(%r14), %rcx      # rcx = n - 2 (exclusive upper bound)
.L_k_loop_B_scalar_body:
    cmpq    %rcx, %rax
    jge     .L_k_loop_B_end

    # r10 = &A[i][j][0], r11 = &B[i][j][0]
    leaq    (%r10,%rax,8), %r12 # r12 = &A[i][j][k]

    # Load scalars
    movsd   (%r12), %xmm0               # center
    movsd   -8(%r12), %xmm1             # k-1
    movsd   8(%r12), %xmm2              # k+1
    movsd   (%r12,%rdx), %xmm3          # j+1
    movsd   (%r12,%r9), %xmm4           # j-1
    movsd   (%r12,%rsi), %xmm5          # i+1
    movsd   (%r12,%r8), %xmm6           # i-1

    # Compute
    addsd   %xmm2, %xmm1                # xmm1 = k-1 + k+1
    addsd   %xmm0, %xmm0                # xmm0 = 2*center
    subsd   %xmm0, %xmm1                # xmm1 = k-1 - 2c + k+1
    mulsd   %xmm15, %xmm1               # xmm1 *= 0.125 (low 64-bit of ymm15)

    addsd   %xmm4, %xmm3                # xmm3 = j-1 + j+1
    addsd   %xmm7, %xmm7                # xmm7 = 2*center (xmm7 was 0? no, xmm7 used above)
    # Need fresh 2*center. xmm0 is 2*center.
    movapd  %xmm0, %xmm7
    subsd   %xmm7, %xmm3                # xmm3 = j-1 - 2c + j+1
    mulsd   %xmm15, %xmm3

    addsd   %xmm6, %xmm5                # xmm5 = i-1 + i+1
    movapd  %xmm0, %xmm7
    subsd   %xmm7, %xmm5                # xmm5 = i-1 - 2c + i+1
    mulsd   %xmm15, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    # xmm0 holds 2*center. Need center. center = xmm0 / 2.
    # Or reload center. Or compute center = xmm0 * 0.5.
    mulsd   (%rip), %xmm0               # xmm0 = center (multiply by 0.5)
    # Constant 0.5 in memory? Or use xmm15 high bits? xmm15 = 0.125.
    # Better: keep center in register.
    # Rewrite scalar: keep center in xmm0.
    # Let's restart scalar block with better register usage.

    # Actually, xmm0 was overwritten to 2*center.
    # We can load center again or divide.
    # Simpler: reload center.
    movsd   (%r12), %xmm0               # center
    addsd   %xmm1, %xmm0                # B = center + sum
    movsd   %xmm0, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .L_k_loop_B_scalar_body

.L_k_loop_B_end:
    addq    $1, %rdi
    jmp     .L_j_loop_B

.L_j_loop_B_end:
    addq    $1, %rbx
    jmp     .L_i_loop_B

.L_i_loop_B_end:

    # ---------------------------------------------------------
    # Step 2: Compute A from B (swap roles of A and B)
    # ---------------------------------------------------------
    movq    $1, %rbx            # i = 1
.L_i_loop_A:
    cmpq    %r14, %rbx
    jge     .L_i_loop_A_end
    leaq    -1(%r14), %rax
    cmpq    %rbx, %rax
    jle     .L_i_loop_A_end

    # Reload base pointers
    movq    16(%rsp), %r13      # A_base
    movq    24(%rsp), %r12      # B_base

    # Precompute base offset for this i-plane: i * n^2
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n^2
    leaq    (%r12,%rax,8), %r10 # r10 = &B[i][0][0] (Source row base)
    leaq    (%r13,%rax,8), %r11 # r11 = &A[i][0][0] (Dest row base)

    movq    $1, %rdi            # j = 1
.L_j_loop_A:
    cmpq    %r14, %rdi
    jge     .L_j_loop_A_end
    leaq    -1(%r14), %rax
    cmpq    %rdi, %rax
    jle     .L_j_loop_A_end

    # Precompute row offset: j * n
    movq    %rdi, %rax
    imulq   %r14, %rax          # rax = j * n
    leaq    (%r10,%rax,8), %r10 # r10 = &B[i][j][0]
    leaq    (%r11,%rax,8), %r11 # r11 = &A[i][j][0]

    # Strides (same as before)
    movq    %r14, %rdx
    shlq    $3, %rdx            # rdx = j_stride
    movq    %rbp, %rsi
    shlq    $3, %rsi            # rsi = i_stride

    movq    %rdx, %r9
    negq    %r9                 # r9 = -j_stride
    movq    %rsi, %r8
    negq    %r8                 # r8 = -i_stride

    leaq    -4(%r14), %rcx      # rcx = n - 4
    movq    $1, %rax            # k = 1

.L_k_loop_A_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_A_scalar

    leaq    (%r10,%rax,8), %r12 # r12 = &B[i][j][k] (source center)

    vmovupd (%r12), %ymm0
    vmovupd -8(%r12), %ymm1
    vmovupd 8(%r12), %ymm2
    vmovupd (%r12,%rdx), %ymm3
    vmovupd (%r12,%r9), %ymm4
    vmovupd (%r12,%rsi), %ymm5
    vmovupd (%r12,%r8), %ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vsubpd  %ymm0, %ymm0, %ymm1
    vaddpd  %ymm0, %ymm0, %ymm1
    vsubpd  %ymm1, %ymm7, %ymm7
    vmulpd  %ymm15, %ymm7, %ymm7

    vaddpd  %ymm3, %ymm4, %ymm1
    vsubpd  %ymm0, %ymm0, %ymm2
    vaddpd  %ymm0, %ymm0, %ymm2
    vsubpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1

    vaddpd  %ymm5, %ymm6, %ymm2
    vsubpd  %ymm0, %ymm0, %ymm3
    vaddpd  %ymm0, %ymm0, %ymm3
    vsubpd  %ymm3, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2

    vaddpd  %ymm7, %ymm1, %ymm7
    vaddpd  %ymm7, %ymm2, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm0

    vmovupd %ymm0, (%r11,%rax,8) # Store to A

    addq    $4, %rax
    jmp     .L_k_loop_A_vec

.L_k_loop_A_scalar:
    leaq    -2(%r14), %rcx
.L_k_loop_A_scalar_body:
    cmpq    %rcx, %rax
    jge     .L_k_loop_A_end

    leaq    (%r10,%rax,8), %r12 # &B[i][j][k]

    movsd   (%r12), %xmm0
    movsd   -8(%r12), %xmm1
    movsd   8(%r12), %xmm2
    movsd   (%r12,%rdx), %xmm3
    movsd   (%r12,%r9), %xmm4
    movsd   (%r12,%rsi), %xmm5
    movsd   (%r12,%r8), %xmm6

    addsd   %xmm2, %xmm1
    addsd   %xmm0, %xmm0
    subsd   %xmm0, %xmm1
    mulsd   %xmm15, %xmm1

    addsd   %xmm4, %xmm3
    movapd  %xmm0, %xmm7
    subsd   %xmm7, %xmm3
    mulsd   %xmm15, %xmm3

    addsd   %xmm6, %xmm5
    movapd  %xmm0, %xmm7
    subsd   %xmm7, %xmm5
    mulsd   %xmm15, %xmm5

    addsd   %xmm3, %xmm1
    addsd   %xmm5, %xmm1
    movsd   (%r12), %xmm0       # reload center
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r11,%rax,8)

    addq    $1, %rax
    jmp     .L_k_loop_A_scalar_body

.L_k_loop_A_end:
    addq    $1, %rdi
    jmp     .L_j_loop_A

.L_j_loop_A_end:
    addq    $1, %rbx
    jmp     .L_i_loop_A

.L_i_loop_A_end:

    # Decrement tsteps and loop
    decq    %r15
    jnz     .L_tsteps_loop

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size heat3d, .-heat3d
