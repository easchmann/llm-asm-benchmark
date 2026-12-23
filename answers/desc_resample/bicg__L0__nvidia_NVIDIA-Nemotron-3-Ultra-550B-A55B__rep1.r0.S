.section .text
.globl bicg
.type bicg, @function
bicg:
    // Load 7th argument (r) from stack (at 8(%rsp) before any pushes)
    mov 8(%rsp), %r10          // %r10 = r array pointer

    // Save callee-saved registers we will use
    push %r12
    push %r13

    // Arguments:
    // %rdi = m
    // %rsi = n
    // %rdx = A
    // %rcx = s
    // %r8  = q
    // %r9  = p
    // %r10 = r

    // Preserve A in %r13
    mov %rdx, %r13

    // Compute m_vec = m & -4 (largest multiple of 4 <= m)
    mov %rdi, %r12
    and $~3, %r12          // %r12 = m_vec

    // Zero s array (%rcx) of length m (%rdi)
    vxorpd %ymm0, %ymm0, %ymm0   // zero vector
    xor %rax, %rax        // j = 0
.zero_vec:
    cmp %rax, %r12
    jge .zero_scalar
    vmovupd %ymm0, (%rcx, %rax, 8)
    add $4, %rax
    jmp .zero_vec
.zero_scalar:
    cmp %rax, %rdi
    jge .zero_done
    vmovq %xmm0, (%rcx, %rax, 8)
    inc %rax
    jmp .zero_scalar
.zero_done:

    // Outer loop over i (0 .. n-1)
    xor %r11, %r11        // i = 0
.outer_loop:
    cmp %r11, %rsi
    jge .outer_done

    // Load r[i] and broadcast to ymm0
    vmovsd (%r10, %r11, 8), %xmm0
    vpbroadcastsd %xmm0, %ymm0   // ymm0 = r_i

    // Initialize vector q accumulator (ymm1) and scalar q accumulator (xmm6)
    vxorpd %ymm1, %ymm1, %ymm1
    vxorpd %xmm6, %xmm6, %xmm6

    // Compute row pointer: row = A + i * m * 8
    mov %rdi, %rax
    imul %r11, %rax       // rax = i * m
    shl $3, %rax          // rax = i * m * 8
    add %r13, %rax        // rax = row_ptr (A + i*m*8)

    // Vector inner loop: j from 0 to m_vec-1 step 4
    xor %rdx, %rdx        // j = 0
.inner_vec_loop:
    cmp %rdx, %r12
    jge .inner_vec_done

    // Load A[i*m + j] (4 doubles)
    vmovupd (%rax, %rdx, 8), %ymm2
    // Load p[j]
    vmovupd (%r9, %rdx, 8), %ymm3
    // q_vec += A * p
    vmulpd %ymm2, %ymm3, %ymm4
    vaddpd %ymm4, %ymm1, %ymm1

    // s update: load s[j]
    vmovupd (%rcx, %rdx, 8), %ymm4
    // ymm5 = r_i * A
    vmulpd %ymm0, %ymm2, %ymm5
    // s += r_i * A
    vaddpd %ymm5, %ymm4, %ymm4
    // store s[j]
    vmovupd %ymm4, (%rcx, %rdx, 8)

    add $4, %rdx
    jmp .inner_vec_loop

.inner_vec_done:
    // Scalar inner loop: j from m_vec to m-1
    cmp %rdx, %rdi
    jge .inner_done
.inner_scalar_loop:
    // Load A[i*m + j] scalar
    vmovsd (%rax, %rdx, 8), %xmm2
    // Load p[j] scalar
    vmovsd (%r9, %rdx, 8), %xmm3
    // q_scalar += A * p
    vmulsd %xmm2, %xmm3, %xmm7
    vaddsd %xmm7, %xmm6, %xmm6

    // s update
    vmovsd (%rcx, %rdx, 8), %xmm4
    vmulsd %xmm0, %xmm2, %xmm5   // xmm0 has r_i in low 64 bits
    vaddsd %xmm5, %xmm4, %xmm4
    vmovsd %xmm4, (%rcx, %rdx, 8)

    inc %rdx
    cmp %rdx, %rdi
    jl .inner_scalar_loop

.inner_done:
    // Horizontal sum of ymm1 (vector q accumulator) -> xmm1
    vextractf128 $1, %ymm1, %xmm2   // high 128 bits
    vaddpd %xmm2, %xmm1, %xmm1      // xmm1 = low + high
    vhaddpd %xmm1, %xmm1, %xmm1     // xmm1[0] = sum of all 4

    // Add scalar remainder (xmm6)
    vaddsd %xmm6, %xmm1, %xmm1

    // Store q[i]
    vmovsd %xmm1, (%r8, %r11, 8)

    inc %r11
    jmp .outer_loop

.outer_done:
    pop %r13
    pop %r12
    ret
