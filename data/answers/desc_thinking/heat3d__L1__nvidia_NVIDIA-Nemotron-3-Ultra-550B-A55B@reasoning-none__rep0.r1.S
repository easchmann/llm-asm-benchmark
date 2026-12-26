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
    jge     .L_i_loop_B_end     # if i >= n, exit (interior is 1..n-2, loop condition i < n-1)
    leaq    -1(%r14), %rax      # rax = n - 1
    cmpq    %rbx, %rax
    jle     .L_i_loop_B_end     # if i >= n-1, exit

    # Precompute base offset for this i-plane: i * n^2
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n^2
    leaq    (%r13,%rax,8), %r8  # r8 = &A[i][0][0]
    leaq    (%r12,%rax,8), %r9  # r9 = &B[i][0][0]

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
    leaq    (%r8,%rax,8), %r10  # r10 = &A[i][j][0]
    leaq    (%r9,%rax,8), %r11  # r11 = &B[i][j][0]

    # k loop: k = 1 to n-2, step 4 (vectorized)
    movq    $1, %rax            # k = 1
    # Precompute strides in bytes
    movq    %r14, %rdx
    shlq    $3, %rdx            # rdx = n * 8 (j-stride bytes)
    movq    %rbp, %rsi
    shlq    $3, %rsi            # rsi = n^2 * 8 (i-stride bytes)
    leaq    -3(%r14), %rcx      # rcx = n - 3 (max k for vector start is n-4, loop while k <= n-4)
                                # Condition: k < n-1 (scalar). Vector: k <= n-4.
                                # We loop while rax <= rcx - 1? No.
                                # k goes 1, 5, 9... Max k such that k+3 <= n-2 => k <= n-5.
                                # Let's use limit = n - 4. Loop while k <= n-4.
    leaq    -4(%r14), %rcx      # rcx = n - 4

.L_k_loop_B_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_B_scalar  # if k > n-4, goto scalar

    # Pointers for current k (rax)
    # a_c = r10 + rax*8
    leaq    (%r10,%rax,8), %r8      # r8 = &A[i][j][k] (center)
    leaq    -8(%r8), %r9            # r9 = &A[i][j][k-1]
    leaq    8(%r8), %r10            # r10 = &A[i][j][k+1] (Note: r10 overwritten, save base?)
    # We need r10 base for next iteration and j/i neighbors.
    # Save base pointers in callee-saved or stack? Use other regs.
    # Available: r8, r9, r10, r11, r12, r13, r14, r15, rbp, rbx, rdi, rsi, rdx, rcx, rax.
    # r13=A_base, r12=B_base, r14=n, r15=tsteps, rbp=n^2, rbx=i, rdi=j, rax=k.
    # rdx = j_stride, rsi = i_stride.
    # r8, r9, r10, r11, rcx free.
    # r11 = &B[i][j][0] (store base).
    # Let's use r8 for center, r9 for k-1, r10 for k+1.
    # r11 for store dest.
    # Need j+1, j-1, i+1, i-1 bases.
    # j+1 base = r10_base + rdx. But r10_base is in... we overwrote r10.
    # Save r10_base (A_row) in rbx? rbx is i.
    # Save r11_base (B_row) in rbp? rbp is n^2.
    # Use stack or spill.
    # Better register allocation:
    # r8 = A_row_base (&A[i][j][0])
    # r9 = B_row_base (&B[i][j][0])
    # r10 = j_stride (rdx)
    # r11 = i_stride (rsi)
    # rax = k
    # rbx = i
    # rdi = j
    # rdx, rsi free for address calc.
    # r12, r13, r14, r15, rbp fixed.
    # rcx = limit (n-4)

    # Re-organize registers inside j-loop:
    # r8 = &A[i][j][0]
    # r9 = &B[i][j][0]
    # r10 = j_stride_bytes (n*8)
    # r11 = i_stride_bytes (n^2*8)
    # rax = k
    # rcx = k_limit_vec (n-4)
    # rdx, rsi, rdi, rbx free for temps.

    # Load center, k-1, k+1
    vmovupd (%r8,%rax,8), %ymm0     # ymm0 = A_c (center)
    vmovupd -8(%r8,%rax,8), %ymm1   # ymm1 = A_k-1
    vmovupd 8(%r8,%rax,8), %ymm2    # ymm2 = A_k+1

    # j+1, j-1
    vmovupd (%r8,%rax,8,%r10,1), %ymm3   # ymm3 = A_j+1 (r8 + k*8 + j_stride)
    vmovupd (%r8,%rax,8,%r10,-1), %ymm4  # ymm4 = A_j-1 (r8 + k*8 - j_stride)

    # i+1, i-1
    vmovupd (%r8,%rax,8,%r11,1), %ymm5   # ymm5 = A_i+1
    vmovupd (%r8,%rax,8,%r11,-1), %ymm6  # ymm6 = A_i-1

    # Compute Laplacian
    # d2x = A_k+1 - 2*A_c + A_k-1
    vaddpd  %ymm1, %ymm2, %ymm7     # ymm7 = A_k-1 + A_k+1
    vmulpd  %ymm14, %ymm0, %ymm8    # ymm8 = 2.0 * A_c
    vsubpd  %ymm8, %ymm7, %ymm7     # ymm7 = d2x

    # d2y = A_j+1 - 2*A_c + A_j-1
    vaddpd  %ymm4, %ymm3, %ymm8     # ymm8 = A_j-1 + A_j+1
    vmulpd  %ymm14, %ymm0, %ymm9    # ymm9 = 2.0 * A_c
    vsubpd  %ymm9, %ymm8, %ymm8     # ymm8 = d2y

    # d2z = A_i+1 - 2*A_c + A_i-1
    vaddpd  %ymm6, %ymm5, %ymm9     # ymm9 = A_i-1 + A_i+1
    vmulpd  %ymm14, %ymm0, %ymm10   # ymm10 = 2.0 * A_c
    vsubpd  %ymm10, %ymm9, %ymm9    # ymm9 = d2z

    # Sum
    vaddpd  %ymm8, %ymm7, %ymm7     # d2x + d2y
    vaddpd  %ymm9, %ymm7, %ymm7     # + d2z

    # Scale 0.125
    vmulpd  %ymm15, %ymm7, %ymm7

    # Result = A_c + scaled_laplacian
    vaddpd  %ymm0, %ymm7, %ymm0

    # Store to B
    vmovupd %ymm0, (%r9,%rax,8)

    addq    $4, %rax                # k += 4
    jmp     .L_k_loop_B_vec

.L_k_loop_B_scalar:
    # Scalar cleanup: k from rax to n-2
    # Limit check: k < n-1 (i.e., k <= n-2)
    leaq    -1(%r14), %rcx          # rcx = n - 1
    jmp     .L_k_loop_B_scalar_check

.L_k_loop_B_scalar_body:
    # r8 = A_row, r9 = B_row, r10 = j_stride, r11 = i_stride, rax = k
    # Load center
    movsd   (%r8,%rax,8), %xmm0     # A_c
    # k-1, k+1
    movsd   -8(%r8,%rax,8), %xmm1   # A_km1
    movsd   8(%r8,%rax,8), %xmm2    # A_kp1
    # j+1, j-1
    movsd   (%r8,%rax,8,%r10,1), %xmm3  # A_jp1
    movsd   (%r8,%rax,8,%r10,-1), %xmm4 # A_jm1
    # i+1, i-1
    movsd   (%r8,%rax,8,%r11,1), %xmm5  # A_ip1
    movsd   (%r8,%rax,8,%r11,-1), %xmm6 # A_im1

    # Compute using xmm (scalar double)
    # d2x = xmm2 - 2*xmm0 + xmm1
    mulsd   %xmm0, %xmm0            # xmm0 = A_c * A_c? No. Need 2*A_c.
    # Better: load const 2.0 or use addsd.
    addsd   %xmm0, %xmm0            # xmm0 = 2*A_c (but xmm0 was A_c, now 2*A_c. Lost A_c).
    # Save A_c in xmm7
    movapd  %xmm0, %xmm7            # xmm7 = A_c (Wait, xmm0 is 2*A_c now).
    # Reload A_c? Or compute differently.
    # d2x = (xmm1 + xmm2) - 2*xmm0_orig
    movapd  %xmm0, %xmm7            # Save 2*A_c in xmm7
    addsd   %xmm1, %xmm2            # xmm2 = A_km1 + A_kp1
    subsd   %xmm7, %xmm2            # xmm2 = d2x

    # d2y = (xmm3 + xmm4) - 2*A_c
    addsd   %xmm3, %xmm4            # xmm4 = A_jm1 + A_jp1
    subsd   %xmm7, %xmm4            # xmm4 = d2y

    # d2z = (xmm5 + xmm6) - 2*A_c
    addsd   %xmm5, %xmm6            # xmm6 = A_im1 + A_ip1
    subsd   %xmm7, %xmm6            # xmm6 = d2z

    # Sum
    addsd   %xmm4, %xmm2            # d2x + d2y
    addsd   %xmm6, %xmm2            # + d2z

    # Scale 0.125 (multiply by 0.125)
    # 0.125 = 1/8. mulsd with constant.
    movsd   .LC0_125(%rip), %xmm3
    mulsd   %xmm3, %xmm2

    # Result = A_c + ...
    # A_c is lost (xmm7 holds 2*A_c). Reload or save earlier.
    movsd   (%r8,%rax,8), %xmm0     # Reload A_c
    addsd   %xmm2, %xmm0

    # Store
    movsd   %xmm0, (%r9,%rax,8)

.L_k_loop_B_scalar_check:
    incq    %rax
    cmpq    %rcx, %rax
    jl      .L_k_loop_B_scalar_body

.L_j_loop_B_next:
    incq    %rdi                    # j++
    jmp     .L_j_loop_B
.L_j_loop_B_end:
    incq    %rbx                    # i++
    jmp     .L_i_loop_B
.L_i_loop_B_end:

    # ---------------------------------------------------------
    # Step 2: Compute A from B (Swap A and B)
    # ---------------------------------------------------------
    xchgq   %r13, %r12              # Swap base pointers: r13=B, r12=A

    movq    $1, %rbx                # i = 1
.L_i_loop_A:
    cmpq    %r14, %rbx
    jge     .L_i_loop_A_end
    leaq    -1(%r14), %rax
    cmpq    %rbx, %rax
    jle     .L_i_loop_A_end

    movq    %rbx, %rax
    imulq   %rbp, %rax
    leaq    (%r13,%rax,8), %r8      # r8 = &A[i][0][0] (now reading from old B)
    leaq    (%r12,%rax,8), %r9      # r9 = &B[i][0][0] (now writing to old A)

    movq    $1, %rdi                # j = 1
.L_j_loop_A:
    cmpq    %r14, %rdi
    jge     .L_j_loop_A_end
    leaq    -1(%r14), %rax
    cmpq    %rdi, %rax
    jle     .L_j_loop_A_end

    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r8,%rax,8), %r8       # r8 = &A[i][j][0] (reuse r8)
    leaq    (%r9,%rax,8), %r9       # r9 = &B[i][j][0] (reuse r9)

    movq    %r14, %r10
    shlq    $3, %r10                # r10 = j_stride_bytes
    movq    %rbp, %r11
    shlq    $3, %r11                # r11 = i_stride_bytes
    movq    $1, %rax                # k = 1
    leaq    -4(%r14), %rcx          # rcx = n - 4

.L_k_loop_A_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_A_scalar

    vmovupd (%r8,%rax,8), %ymm0
    vmovupd -8(%r8,%rax,8), %ymm1
    vmovupd 8(%r8,%rax,8), %ymm2
    vmovupd (%r8,%rax,8,%r10,1), %ymm3
    vmovupd (%r8,%rax,8,%r10,-1), %ymm4
    vmovupd (%r8,%rax,8,%r11,1), %ymm5
    vmovupd (%r8,%rax,8,%r11,-1), %ymm6

    vaddpd  %ymm1, %ymm2, %ymm7
    vmulpd  %ymm14, %ymm0, %ymm8
    vsubpd  %ymm8, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm3, %ymm8
    vmulpd  %ymm14, %ymm0, %ymm9
    vsubpd  %ymm9, %ymm8, %ymm8

    vaddpd  %ymm6, %ymm5, %ymm9
    vmulpd  %ymm14, %ymm0, %ymm10
    vsubpd  %ymm10, %ymm9, %ymm9

    vaddpd  %ymm8, %ymm7, %ymm7
    vaddpd  %ymm9, %ymm7, %ymm7

    vmulpd  %ymm15, %ymm7, %ymm7
    vaddpd  %ymm0, %ymm7, %ymm0

    vmovupd %ymm0, (%r9,%rax,8)

    addq    $4, %rax
    jmp     .L_k_loop_A_vec

.L_k_loop_A_scalar:
    leaq    -1(%r14), %rcx
    jmp     .L_k_loop_A_scalar_check

.L_k_loop_A_scalar_body:
    movsd   (%r8,%rax,8), %xmm0
    movsd   -8(%r8,%rax,8), %xmm1
    movsd   8(%r8,%rax,8), %xmm2
    movsd   (%r8,%rax,8,%r10,1), %xmm3
    movsd   (%r8,%rax,8,%r10,-1), %xmm4
    movsd   (%r8,%rax,8,%r11,1), %xmm5
    movsd   (%r8,%rax,8,%r11,-1), %xmm6

    addsd   %xmm0, %xmm0            # 2*A_c
    movapd  %xmm0, %xmm7            # save 2*A_c
    addsd   %xmm1, %xmm2            # A_km1 + A_kp1
    subsd   %xmm7, %xmm2            # d2x
    addsd   %xmm3, %xmm4            # A_jm1 + A_jp1
    subsd   %xmm7, %xmm4            # d2y
    addsd   %xmm5, %xmm6            # A_im1 + A_ip1
    subsd   %xmm7, %xmm6            # d2z
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   .LC0_125(%rip), %xmm2
    movsd   (%r8,%rax,8), %xmm0     # reload A_c
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r9,%rax,8)

.L_k_loop_A_scalar_check:
    incq    %rax
    cmpq    %rcx, %rax
    jl      .L_k_loop_A_scalar_body

.L_j_loop_A_next:
    incq    %rdi
    jmp     .L_j_loop_A
.L_j_loop_A_end:
    incq    %rbx
    jmp     .L_i_loop_A
.L_i_loop_A_end:

    # Swap back pointers (optional, function ends)
    # xchgq %r13, %r12

    decq    %r15
    jnz     .L_tsteps_loop

.L_exit:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.section .rodata
.align 8
.LC0_125:
    .quad 0x3FC0000000000000

.size heat3d, .-heat3d
