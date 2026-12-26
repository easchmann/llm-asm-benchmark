.section .text
.global gesummv
.type gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 ABI Register Mapping:
#   RDI = n (long)
#   RSI = alpha (double, passed in integer register)
#   XMM1 = beta (double)
#   RDX = A (const double*)
#   RCX = B (const double*)
#   R8  = tmp (double*)
#   R9  = x (const double*)
#   Stack (16(%rsp) after prologue) = y (double*)

gesummv:
    # Prologue: save callee-saved registers (RBX, RBP, R12-R15)
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to stable registers
    movq    %rdi, %r15        # r15 = n
    movq    %rdx, %r10        # r10 = A
    movq    %rcx, %r11        # r11 = B
    movq    %r8,  %r12        # r12 = tmp
    movq    %r9,  %r13        # r13 = x
    movq    16(%rsp), %r14    # r14 = y (6 pushes * 8 = 48 bytes offset from RSP, 1st arg at 48+8=56? No.
                              # RSP after 6 pushes points to saved RBX.
                              # Return address at 48(%rsp).
                              # 1st stack arg (y) at 56(%rsp) = 16(%rsp) relative to current RSP? 
                              # Let's check: push rbx (rsp-8), rbp(rsp-16), r12(rsp-24), r13(rsp-32), r14(rsp-40), r15(rsp-48).
                              # Return address at [rsp+48]. Arg y at [rsp+56].
                              # So y is at 56(%rsp) or 8(%r15) if r15=rsp? No, easier: 56(%rsp).
                              # Wait, standard: RSP aligned to 16 before call. Call pushes ret (8). RSP misaligned.
                              # Push 6 regs (48 bytes). RSP aligned again.
                              # Args on stack start at 8(%rsp) relative to aligned RSP? No.
                              # At function entry: RSP points to ret addr.
                              # After 6 pushes: RSP points to saved RBX.
                              # Stack layout (low addr top):
                              # [RSP]     saved RBX
                              # [RSP+8]   saved RBP
                              # [RSP+16]  saved R12
                              # [RSP+24]  saved R13
                              # [RSP+32]  saved R14
                              # [RSP+40]  saved R15
                              # [RSP+48]  Return Address
                              # [RSP+56]  y (8th arg)
                              # So y is at 56(%rsp).
    movq    56(%rsp), %r14    # r14 = y

    # Move alpha (RSI) to XMM0 for broadcasting
    movq    %rsi, %rax        # Use RAX as temporary
    movq    %rax, %xmm0       # xmm0 = alpha (bitcast)

    # Broadcast alpha and beta to YMM registers
    # xmm0 = alpha, xmm1 = beta
    vbroadcastsd  %xmm0, %ymm2    # ymm2 = [alpha, alpha, alpha, alpha]
    vbroadcastsd  %xmm1, %ymm3    # ymm3 = [beta, beta, beta, beta]

    # Check if n >= 4 for vectorized loop
    cmpq    $4, %r15
    jl      .L_scalar_loop_entry

    # Vectorized loop: process 4 elements per inner iteration
    xorq    %rax, %rax            # rax = row index i = 0

.L_vec_outer_loop:
    # Initialize accumulators to zero
    vxorpd  %ymm0, %ymm0, %ymm4   # ymm4 = sum_A (alpha * A_i * x)
    vxorpd  %ymm0, %ymm0, %ymm5   # ymm5 = sum_B (beta * B_i * x)

    xorq    %rbp, %rbp            # rbp = column index j = 0
    xorq    %rbx, %rbx            # rbx = byte offset j*8

.L_vec_inner_loop:
    # Load 4 elements of x (x_j .. x_{j+3})
    vmovupd (%r13, %rbx), %ymm0   # ymm0 = x_vec

    # Load 4 elements of A row i (A[i*n + j] ..)
    # Address = A + i*n*8 + j*8. We maintain rbx = j*8.
    # Base for row i = A + i*n*8. We can compute row base in rdx.
    # But we need i*n. Since n is in r15, we can compute offset.
    # Optimization: precompute row base outside inner loop.
    # However, rbx is j*8. We need base + rbx.
    # Let's use rdx for row base address (A + i*n*8).
    # We update rdx in outer loop.
    # Actually, let's keep rbx as matrix byte offset (i*n*8 + j*8).
    # Inner loop increments rbx by 32.
    # Outer loop resets rbx to i*n*8.
    
    # Load A_vec
    vmovupd (%r10, %rbx), %ymm1   # ymm1 = A_vec
    # Load B_vec
    vmovupd (%r11, %rbx), %ymm6   # ymm6 = B_vec

    # FMA: sum_A += alpha * A_vec * x_vec
    # ymm2 = alpha, ymm0 = x, ymm1 = A
    vfmadd231pd %ymm0, %ymm2, %ymm1  # ymm1 = alpha * A_vec * x_vec
    vaddpd    %ymm1, %ymm4, %ymm4    # ymm4 += ymm1

    # FMA: sum_B += beta * B_vec * x_vec
    # ymm3 = beta, ymm0 = x, ymm6 = B
    vfmadd231pd %ymm0, %ymm3, %ymm6  # ymm6 = beta * B_vec * x_vec
    vaddpd    %ymm6, %ymm5, %ymm5    # ymm5 += ymm6

    addq    $32, %rbx               # advance matrix offset by 4*8
    addq    $4, %rbp                # j += 4
    cmpq    %r15, %rbp
    jl      .L_vec_inner_loop

    # Horizontal sum of ymm4 (sum_A) and ymm5 (sum_B) -> scalar
    # sum_A
    vextractf128 $1, %ymm4, %xmm1   # xmm1 = high 128 bits
    vaddpd    %xmm1, %xmm4, %xmm4   # add low and high
    vhaddpd   %xmm4, %xmm4, %xmm4   # horizontal add (xmm4[0]+xmm4[1], xmm4[0]+xmm4[1])
    # Result in low 64 bits of xmm4

    # sum_B
    vextractf128 $1, %ymm5, %xmm1
    vaddpd    %xmm1, %xmm5, %xmm5
    vhaddpd   %xmm5, %xmm5, %xmm5
    # Result in low 64 bits of xmm5

    # Add sum_A and sum_B -> final y[i]
    vaddsd    %xmm5, %xmm4, %xmm4
    vmovsd    %xmm4, (%r14, %rax, 8) # y[i] = sum_A + sum_B

    incq    %rax                    # i++
    cmpq    %r15, %rax
    jl      .L_vec_outer_loop

    jmp     .L_done

.L_scalar_loop_entry:
    # Transition from AVX to SSE
    vzeroupper

    # Entirely scalar fallback for n < 4
    xorq    %rax, %rax            # i = 0
    # xmm2 low = alpha, xmm3 low = beta (from broadcasts earlier)
    # Ensure they are in xmm regs. vbroadcastsd sets xmm2/xmm3.
    # If we jumped here before broadcasts? No, broadcasts are before cmp.

.L_scalar_outer:
    vxorpd  %xmm4, %xmm4, %xmm4   # sum_A = 0
    vxorpd  %xmm5, %xmm5, %xmm5   # sum_B = 0
    xorq    %rbp, %rbp            # j = 0
    xorq    %rbx, %rbx            # rbx = byte offset j*8

.L_scalar_inner:
    vmovsd  (%r13, %rbx), %xmm0   # x_j
    vmovsd  (%r10, %rbx), %xmm1   # A_ij
    vmovsd  (%r11, %rbx), %xmm6   # B_ij

    vmulsd  %xmm0, %xmm1, %xmm1   # A_ij * x_j
    vmulsd  %xmm0, %xmm6, %xmm6   # B_ij * x_j

    vmulsd  %xmm2, %xmm1, %xmm1   # alpha * A_ij * x_j
    vmulsd  %xmm3, %xmm6, %xmm6   # beta * B_ij * x_j

    vaddsd  %xmm1, %xmm4, %xmm4   # sum_A
    vaddsd  %xmm6, %xmm5, %xmm5   # sum_B

    addq    $8, %rbx
    incq    %rbp
    cmpq    %r15, %rbp
    jl      .L_scalar_inner

    vaddsd  %xmm5, %xmm4, %xmm4   # sum_A + sum_B
    vmovsd  %xmm4, (%r14, %rax, 8) # y[i]

    incq    %rax
    cmpq    %r15, %rax
    jl      .L_scalar_outer

.L_done:
    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gesummv, .-gesummv
