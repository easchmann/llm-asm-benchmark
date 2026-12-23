.section .text
.globl bicg
.type bicg, @function
bicg:
    // Load 7th argument (r) from stack before pushing callee-saved registers
    movq 8(%rsp), %r10          // r

    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Move arguments to callee-saved registers
    movq %rdi, %rbx             // m
    movq %rsi, %rbp             // n
    movq %rdx, %r12             // A
    movq %rcx, %r13             // s
    movq %r8,  %r14             // q
    movq %r9,  %r15             // p

    // Precompute m*8 for row stride
    leaq (,%rbx,8), %r8         // r8 = m * 8

    // Compute vector limit: largest multiple of 4 <= m
    movq %rbx, %r9
    andq $-4, %r9               // r9 = m & ~3

    // Zero s array (size m)
    vxorpd %ymm0, %ymm0, %ymm0
    xorq %rdi, %rdi
.Lzero_vec:
    cmpq %rdi, %r9
    jge .Lzero_vec_end
    vmovupd %ymm0, (%r13,%rdi,8)
    addq $4, %rdi
    jmp .Lzero_vec
.Lzero_vec_end:
.Lzero_rem:
    cmpq %rdi, %rbx
    jge .Lzero_done
    movq $0, (%r13,%rdi,8)
    incq %rdi
    jmp .Lzero_rem
.Lzero_done:

    // Outer loop over rows (i = 0 to n-1)
    movq %rbp, %rcx             // rcx = n
    movq %r12, %r11             // rowA = A
    movq %r14, %rdx             // q_ptr = q
    movq %r10, %rax             // r_ptr = r

.Louter:
    // Load r[i] and broadcast
    vmovsd (%rax), %xmm2
    vbroadcastsd %xmm2, %ymm2

    // Initialize accumulators
    vxorpd %ymm4, %ymm4, %ymm4  // vector q_i accumulator
    vxorpd %xmm5, %xmm5, %xmm5  // scalar q_i accumulator

    xorq %rdi, %rdi             // j = 0

    // Vectorized inner loop (4 columns per iteration)
.Linner_vec:
    cmpq %rdi, %r9
    jge .Linner_vec_end

    vmovupd (%r11,%rdi,8), %ymm0        // A_vec
    vmovupd (%r15,%rdi,8), %ymm1        // p_vec
    vfmadd231pd %ymm0, %ymm1, %ymm4     // ymm4 += ymm0 * ymm1

    vmovupd (%r13,%rdi,8), %ymm3        // s_vec
    vfmadd213pd %ymm2, %ymm0, %ymm3     // ymm3 = ymm3 + ymm2 * ymm0
    vmovupd %ymm3, (%r13,%rdi,8)        // store back s

    addq $4, %rdi
    jmp .Linner_vec

.Linner_vec_end:
    // Horizontal sum of ymm4 into xmm5
    vextractf128 $1, %ymm4, %xmm6
    vaddpd %xmm6, %xmm4, %xmm4
    vhaddpd %xmm4, %xmm4, %xmm4
    vaddsd %xmm4, %xmm5, %xmm5

    // Remainder loop (scalar)
.Linner_rem:
    cmpq %rdi, %rbx
    jge .Linner_rem_end

    vmovsd (%r11,%rdi,8), %xmm0         // A_ij
    vmulsd (%r15,%rdi,8), %xmm0, %xmm1  // A_ij * p_j
    vaddsd %xmm1, %xmm5, %xmm5          // accumulate q_i

    vmulsd %xmm2, %xmm0, %xmm0          // A_ij * r_i
    vaddsd (%r13,%rdi,8), %xmm0, %xmm0  // s_j += ...
    vmovsd %xmm0, (%r13,%rdi,8)         // store s_j

    incq %rdi
    jmp .Linner_rem

.Linner_rem_end:
    // Store q[i]
    vmovsd %xmm5, (%rdx)

    // Advance to next row
    addq %r8, %r11          // rowA += m*8
    addq $8, %rdx           // q_ptr += 8
    addq $8, %rax           // r_ptr += 8
    decq %rcx
    jnz .Louter

    // Restore callee-saved registers and return
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size bicg, .-bicg
