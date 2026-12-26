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
    jge     .L_i_loop_B_end     # if i >= n, exit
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
    leaq    (%r8,%rax,8), %r10  # r10 = &A[i][j][0] (A_row_base)
    leaq    (%r9,%rax,8), %r11  # r11 = &B[i][j][0] (B_row_base)

    # Precompute strides in bytes
    movq    %r14, %rdx
    shlq    $3, %rdx            # rdx = n * 8 (j-stride bytes)
    movq    %rbp, %rsi
    shlq    $3, %rsi            # rsi = n^2 * 8 (i-stride bytes)
    leaq    -4(%r14), %rcx      # rcx = n - 4 (max k for vector start: k <= n-4)

    movq    $1, %rax            # k = 1

.L_k_loop_B_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_B_scalar  # if k > n-4, goto scalar

    # Load center, k-1, k+1
    vmovupd (%r10,%rax,8), %ymm0     # ymm0 = A_c (center)
    vmovupd -8(%r10,%rax,8), %ymm1   # ymm1 = A_k-1
    vmovupd 8(%r10,%rax,8), %ymm2    # ymm2 = A_k+1

    # j+1, j-1 (r10 + k*8 +/- j_stride)
    leaq    (%r10,%rax,8), %r8       # r8 = &A[i][j][k] (temp base for indexed addressing)
    vmovupd (%r8,%rdx,1), %ymm3      # ymm3 = A_j+1
    vmovupd (%r8,%rdx,-1), %ymm4     # ymm4 = A_j-1

    # i+1, i-1 (r10 + k*8 +/- i_stride)
    vmovupd (%r8,%rsi,1), %ymm5      # ymm5 = A_i+1
    vmovupd (%r8,%rsi,-1), %ymm6     # ymm6 = A_i-1

    # Compute Laplacian
    # d2x = A_k+1 - 2*A_c + A_k-1
    vaddpd  %ymm1, %ymm2, %ymm7      # ymm7 = A_k-1 + A_k+1
    vmulpd  %ymm14, %ymm0, %ymm8     # ymm8 = 2.0 * A_c
    vsubpd  %ymm8, %ymm7, %ymm7      # ymm7 = d2x

    # d2y = A_j+1 - 2*A_c + A_j-1
    vaddpd  %ymm4, %ymm3, %ymm8      # ymm8 = A_j-1 + A_j+1
    vmulpd  %ymm14, %ymm0, %ymm9     # ymm9 = 2.0 * A_c
    vsubpd  %ymm9, %ymm8, %ymm8      # ymm8 = d2y

    # d2z = A_i+1 - 2*A_c + A_i-1
    vaddpd  %ymm6, %ymm5, %ymm9      # ymm9 = A_i-1 + A_i+1
    vmulpd  %ymm14, %ymm0, %ymm10    # ymm10 = 2.0 * A_c
    vsubpd  %ymm10, %ymm9, %ymm9     # ymm9 = d2z

    # Sum
    vaddpd  %ymm8, %ymm7, %ymm7      # d2x + d2y
    vaddpd  %ymm9, %ymm7, %ymm7      # + d2z

    # Scale 0.125
    vmulpd  %ymm15, %ymm7, %ymm7

    # Result = A_c + scaled_laplacian
    vaddpd  %ymm0, %ymm7, %ymm0

    # Store to B
    vmovupd %ymm0, (%r11,%rax,8)

    addq    $4, %rax                # k += 4
    jmp     .L_k_loop_B_vec

.L_k_loop_B_scalar:
    # Scalar cleanup: k from rax to n-2
    leaq    -1(%r14), %rcx          # rcx = n - 1 (limit k < n-1)

.L_k_loop_B_scalar_check:
    cmpq    %rcx, %rax
    jge     .L_j_loop_B_next

    # r10 = A_row, r11 = B_row, rdx = j_stride, rsi = i_stride, rax = k
    # Load center
    movsd   (%r10,%rax,8), %xmm0     # A_c
    # k-1, k+1
    movsd   -8(%r10,%rax,8), %xmm1   # A_km1
    movsd   8(%r10,%rax,8), %xmm2    # A_kp1
    # j+1, j-1
    leaq    (%r10,%rax,8), %r8
    movsd   (%r8,%rdx,1), %xmm3      # A_jp1
    movsd   (%r8,%rdx,-1), %xmm4     # A_jm1
    # i+1, i-1
    movsd   (%r8,%rsi,1), %xmm5      # A_ip1
    movsd   (%r8,%rsi,-1), %xmm6     # A_im1

    # Compute using xmm (scalar double)
    # d2x = (xmm1 + xmm2) - 2*xmm0
    addsd   %xmm0, %xmm0             # xmm0 = 2*A_c
    movapd  %xmm0, %xmm7             # save 2*A_c in xmm7
    addsd   %xmm1, %xmm2             # xmm2 = A_km1 + A_kp1
    subsd   %xmm7, %xmm2             # xmm2 = d2x

    # d2y = (xmm3 + xmm4) - 2*A_c
    addsd   %xmm3, %xmm4             # xmm4 = A_jm1 + A_jp1
    subsd   %xmm7, %xmm4             # xmm4 = d2y

    # d2z = (xmm5 + xmm6) - 2*A_c
    addsd   %xmm5, %xmm6             # xmm6 = A_im1 + A_ip1
    subsd   %xmm7, %xmm6             # xmm6 = d2z

    # Sum
    addsd   %xmm4, %xmm2             # d2x + d2y
    addsd   %xmm6, %xmm2             # + d2z

    # Scale 0.125
    mulsd   cst_0_125(%rip), %xmm2

    # Result = A_c + ...
    movsd   (%r10,%rax,8), %xmm0     # Reload A_c
    addsd   %xmm2, %xmm0

    # Store
    movsd   %xmm0, (%r11,%rax,8)

    incq    %rax
    jmp     .L_k_loop_B_scalar_check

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
    leaq    (%r13,%rax,8), %r8      # r8 = &A[i][0][0] (reading from old B)
    leaq    (%r12,%rax,8), %r9      # r9 = &B[i][0][0] (writing to old A)

    movq    $1, %rdi                # j = 1
.L_j_loop_A:
    cmpq    %r14, %rdi
    jge     .L_j_loop_A_end
    leaq    -1(%r14), %rax
    cmpq    %rdi, %rax
    jle     .L_j_loop_A_end

    movq    %rdi, %rax
    imulq   %r14, %rax
    leaq    (%r8,%rax,8), %r10      # r10 = &A[i][j][0]
    leaq    (%r9,%rax,8), %r11      # r11 = &B[i][j][0]

    movq    %r14, %rdx
    shlq    $3, %rdx                # rdx = j_stride_bytes
    movq    %rbp, %rsi
    shlq    $3, %rsi                # rsi = i_stride_bytes
    leaq    -4(%r14), %rcx          # rcx = n - 4

    movq    $1, %rax                # k = 1

.L_k_loop_A_vec:
    cmpq    %rcx, %rax
    jg      .L_k_loop_A_scalar

    vmovupd (%r10,%rax,8), %ymm0
    vmovupd -8(%r10,%rax,8), %ymm1
    vmovupd 8(%r10,%rax,8), %ymm2
    leaq    (%r10,%rax,8), %r8
    vmovupd (%r8,%rdx,1), %ymm3
    vmovupd (%r8,%rdx,-1), %ymm4
    vmovupd (%r8,%rsi,1), %ymm5
    vmovupd (%r8,%rsi,-1), %ymm6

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

    vmovupd %ymm0, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_k_loop_A_vec

.L_k_loop_A_scalar:
    leaq    -1(%r14), %rcx

.L_k_loop_A_scalar_check:
    cmpq    %rcx, %rax
    jge     .L_j_loop_A_next

    movsd   (%r10,%rax,8), %xmm0
    movsd   -8(%r10,%rax,8), %xmm1
    movsd   8(%r10,%rax,8), %xmm2
    leaq    (%r10,%rax,8), %r8
    movsd   (%r8,%rdx,1), %xmm3
    movsd   (%r8,%rdx,-1), %xmm4
    movsd   (%r8,%rsi,1), %xmm5
    movsd   (%r8,%rsi,-1), %xmm6

    addsd   %xmm0, %xmm0
    movapd  %xmm0, %xmm7
    addsd   %xmm1, %xmm2
    subsd   %xmm7, %xmm2
    addsd   %xmm3, %xmm4
    subsd   %xmm7, %xmm4
    addsd   %xmm5, %xmm6
    subsd   %xmm7, %xmm6
    addsd   %xmm4, %xmm2
    addsd   %xmm6, %xmm2
    mulsd   cst_0_125(%rip), %xmm2
    movsd   (%r10,%rax,8), %xmm0
    addsd   %xmm2, %xmm0
    movsd   %xmm0, (%r11,%rax,8)

    incq    %rax
    jmp     .L_k_loop_A_scalar_check

.L_j_loop_A_next:
    incq    %rdi
    jmp     .L_j_loop_A
.L_j_loop_A_end:
    incq    %rbx
    jmp     .L_i_loop_A
.L_i_loop_A_end:

    # Swap back pointers not strictly needed as function returns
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

.size heat3d, .-heat3d
