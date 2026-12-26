    .text
    .globl gemm
    .type gemm, @function

gemm:
    # System V AMD64 calling convention:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    # Save parameters
    mov    %rdi, %r10          # r10 = ni
    mov    %rsi, %r11          # r11 = nj
    mov    %rdx, %r12          # r12 = nk
    mov    %rcx, %r13          # r13 = C
    mov    %r8,  %r14          # r14 = A
    mov    %r9,  %r15          # r15 = B

    # Broadcast alpha and beta to ymm registers
    vbroadcastsd %xmm0, %ymm0  # ymm0 = alpha (broadcast)
    vbroadcastsd %xmm1, %ymm1  # ymm1 = beta (broadcast)

    # Compute C = beta * C + alpha * (A * B)
    # Loop order: i, j, k (with blocking)

    # i-block loop
    xor    %rbx, %rbx          # rbx = i_block = 0
i_block_loop:
    cmp    %r10, %rbx
    jge    done

    # Determine i_block_size (min(IB, ni-i_block))
    mov    $32, %rax           # IB = 32
    mov    %r10, %rdx
    sub    %rbx, %rdx          # remaining = ni - i_block
    cmp    %rdx, %rax
    cmovg  %rdx, %rax          # if IB > remaining, use remaining
    mov    %rax, %rsi          # rsi = i_block_size

    # j-block loop
    xor    %rcx, %rcx          # rcx = j_block = 0
j_block_loop:
    cmp    %r11, %rcx
    jge    i_block_next

    # Determine j_block_size (min(JB, nj-j_block))
    mov    $32, %rax
    mov    %r11, %rdx
    sub    %rcx, %rdx
    cmp    %rdx, %rax
    cmovg  %rdx, %rax
    mov    %rax, %rdi          # rdi = j_block_size

    # Compute C_block += alpha * A_block * B_block
    # Block bounds:
    #   i0 = rbx, i1 = rbx + rsi
    #   j0 = rcx, j1 = rcx + rdi
    #   k0 = 0,   k1 = nk (no blocking in k)

    # For each i in block:
    mov    %rbx, %r8           # r8 = i = i_block_start
i_loop:
    mov    %rcx, %r9           # r9 = j = j_block_start
j_loop:
    # C[i][j] = beta * C[i][j] + alpha * sum_k(A[i][k] * B[k][j])
    # We'll accumulate in ymm2..ymm5 (4 doubles at a time) for k-loop

    # Initialize accumulation registers to 0
    vxorpd %ymm2, %ymm2, %ymm2 # acc0 = 0
    vxorpd %ymm3, %ymm3, %ymm3 # acc1 = 0
    vxorpd %ymm4, %ymm4, %ymm4 # acc2 = 0
    vxorpd %ymm5, %ymm5, %ymm5 # acc3 = 0

    # Load current C element (C[i][j]) into ymm6 (4 doubles, but we'll use only first)
    imul   %r11, %r8, %rdx     # rdx = i * nj
    add    %r9, %rdx           # rdx = i*nj + j
    lea    (%r13,%rdx,8), %r10 # r10 = &C[i][j]

    # k loop (takes nk steps)
    xor    %rax, %rax          # rax = k = 0
k_loop:
    # Load A[i][k] and A[i][k+1]... up to 4
    imul   %r12, %r8, %rdx     # rdx = i * nk
    add    %rax, %rdx          # rdx = i*nk + k
    lea    (%r14,%rdx,8), %r11 # r11 = &A[i][k]

    # Load B[k][j] to B[k][j+3]
    imul   %r11, %rax, %rdx    # rdx = k * nj
    add    %r9, %rdx           # rdx = k*nj + j
    lea    (%r15,%rdx,8), %r12 # r12 = &B[k][j]

    # Check if we can do 4 at a time (k+3 < nk and j+3 < nj)
    mov    %r12, %rdx          # rdx = nk - k
    sub    %rax, %rdx
    cmp    $4, %rdx
    jl     k_scalar

    # 4-way unrolled vector version
    vmovupd (%r11), %ymm6      # ymm6 = A[i][k..k+3]
    vmovupd (%r12), %ymm7      # ymm7 = B[k][j..j+3]
    vbroadcastsd 0(%r11), %ymm8 # broadcast A[i][k] to all
    vbroadcastsd 8(%r11), %ymm9 # broadcast A[i][k+1]
    vbroadcastsd 16(%r11), %ymm10 # A[i][k+2]
    vbroadcastsd 24(%r11), %ymm11 # A[i][k+3]

    # Multiply and add for each a_value
    vmulpd  %ymm7, %ymm8, %ymm12  # a0 * B[k][j..j+3]
    vaddpd  %ymm12, %ymm2, %ymm2  # acc0 += ...
    vmulpd  %ymm7, %ymm9, %ymm12  # a1 * B[k][j..j+3]
    vaddpd  %ymm12, %ymm3, %ymm3  # acc1 += ...
    vmulpd  %ymm7, %ymm10, %ymm12 # a2 * B[k][j..j+3]
    vaddpd  %ymm12, %ymm4, %ymm4  # acc2 += ...
    vmulpd  %ymm7, %ymm11, %ymm12 # a3 * B[k][j..j+3]
    vaddpd  %ymm12, %ymm5, %ymm5  # acc3 += ...

    add    $4, %rax             # k += 4
    jmp    k_loop_check

k_scalar:
    # Handle remainder (1 to 3 elements)
    scalar_k:
    # Check if k < nk
    cmp    %r12, %rax
    jge    end_k

    # Load scalar A[i][k] and broadcast
    vmovsd (%r11), %xmm6
    vbroadcastsd %xmm6, %ymm6   # ymm6 = A[i][k] broadcast

    # Load B[k][j..j+3] (may read beyond but safe)
    vmovupd (%r12), %ymm7       # ymm7 = B[k][j..j+3]

    # Multiply and add into acc[0]
    vmulpd %ymm7, %ymm6, %ymm12
    vaddpd %ymm12, %ymm2, %ymm2

    inc    %rax                 # k++
    add    $8, %r11             # move to next A element
    add    $8, %r12             # move to next B row start
    jmp    scalar_k

k_loop_check:
    cmp    %r12, %rax
    jl     k_loop

end_k:
    # Now we have 4 accumulated values acc0..acc3 (each a ymm of 4 doubles)
    # But we only need one value: the sum of the 4 accumulations
    # Actually acc0 contains the sum for column j, acc1 for j+1, etc.
    # But we need to combine them properly:
    #   sum for j   = acc0[0] + acc1[0] + acc2[0] + acc3[0]
    #   sum for j+1 = acc0[1] + acc1[1] + acc2[1] + acc3[1]
    # ...
    # Since we only compute one C[i][j] at a time, we just need the first element of each acc.
    # However, our scalar handling only added to acc0, so for scalar we have acc0 only.
    # For vector case, we need to reduce.

    # Reduce the 4 accumulators (each ymm has 4 doubles)
    vaddpd %ymm3, %ymm2, %ymm2  # acc0+acc1
    vaddpd %ymm5, %ymm4, %ymm4  # acc2+acc3
    vaddpd %ymm4, %ymm2, %ymm2  # acc0+acc1+acc2+acc3

    # Extract the first element (we only needed C[i][j])
    vmovddup %xmm2, %xmm2       # duplicate lower 64 bits
    # Now xmm2[0] = sum of all contributions

    # Compute beta * C[i][j] + alpha * sum
    vmovsd (%r10), %xmm3        # load C[i][j]
    vmulsd %xmm1, %xmm3, %xmm3  # beta * C[i][j]
    vfmadd231sd %xmm0, %xmm2, %xmm3  # fma: beta*C + alpha*sum

    # Store back to C[i][j]
    vmovsd %xmm3, (%r10)

    # Next j
    inc    %r9
    cmp    %rdi, %r9
    jl     j_loop

    # Next i
    inc    %r8
    cmp    %rsi, %r8
    jl     i_loop

    # Next j-block
    add    %rdi, %rcx           # move j_block_start
    jmp    j_block_loop

i_block_next:
    add    %rsi, %rbx           # move i_block_start
    jmp    i_block_loop

done:
    vzeroupper
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret
    .size gemm, .-gemm
