.section .text
.globl bicg
.type bicg, @function
bicg:
    .cfi_startproc
    // Load 7th argument (r) from stack (before pushing rbx)
    mov 8(%rsp), %r10

    // Save callee-saved register
    push %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16

    // Zero s array (length m)
    vxorpd %ymm0, %ymm0, %ymm0          // ymm0 = 0
    mov %rcx, %rax                       // rax = s base
    mov %rdi, %rbx
    shr $2, %rbx                         // rbx = m/4
    test %rbx, %rbx
    jz 1f
    .p2align 4
1:  vmovupd %ymm0, (%rax)                // store 4 zeros
    add $32, %rax
    dec %rbx
    jnz 1b
1:  // remainder (m % 4)
    mov %rdi, %rbx
    and $3, %rbx
    jz 2f
    test %rbx, %rbx
    jz 2f
    vmovsd %xmm0, (%rax)                 // 1st element
    dec %rbx
    jz 2f
    vmovsd %xmm0, 8(%rax)                // 2nd
    dec %rbx
    jz 2f
    vmovsd %xmm0, 16(%rax)               // 3rd
2:

    // Compute stride = m * 8 (bytes per row)
    mov %rdi, %r11
    shl $3, %r11                         // r11 = stride

    // Outer loop over rows (n iterations)
    test %rsi, %rsi
    jz done

outer_loop:
    // Load r[i] and broadcast to ymm0
    vmovsd (%r10), %xmm0
    vbroadcastsd %xmm0, %ymm0

    // Zero q accumulator (vector part)
    vxorpd %ymm1, %ymm1, %ymm1

    // Vectorized inner loop (step 4)
    xor %rax, %rax                       // byte offset = 0
    mov %rdi, %rbx
    shr $2, %rbx                         // rbx = m/4
    test %rbx, %rbx
    jz vector_done
    .p2align 4
vector_loop:
    vmovupd (%rdx, %rax), %ymm2          // load A[i][j..j+3]
    vmovupd (%r9, %rax), %ymm3           // load p[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm1      // qacc += A * p
    vmovupd (%rcx, %rax), %ymm4          // load s[j..j+3]
    vfmadd231pd %ymm0, %ymm2, %ymm4      // s += A * r_i
    vmovupd %ymm4, (%rcx, %rax)          // store s
    add $32, %rax
    dec %rbx
    jnz vector_loop

vector_done:
    // Scalar remainder (m % 4)
    mov %rdi, %rbx
    and $3, %rbx                         // rbx = m % 4
    test %rbx, %rbx
    jz scalar_done
    vxorpd %xmm5, %xmm5, %xmm5           // scalar q accumulator
    .p2align 4
scalar_loop:
    vmovsd (%rdx, %rax), %xmm2           // A element
    vmovsd (%r9, %rax), %xmm3            // p element
    vmulsd %xmm3, %xmm2, %xmm2           // A * p
    vaddsd %xmm2, %xmm5, %xmm5           // accumulate q
    vmovsd (%rcx, %rax), %xmm4           // s element
    vfmadd231sd %xmm0, %xmm2, %xmm4      // s += A * r_i
    vmovsd %xmm4, (%rcx, %rax)           // store s
    add $8, %rax
    dec %rbx
    jnz scalar_loop

scalar_done:
    // Horizontal sum of ymm1 (4 partial sums) + scalar xmm5
    vextractf128 $1, %ymm1, %xmm2        // high 128 bits
    vaddpd %xmm2, %xmm1, %xmm1           // pairwise add low+high
    vhaddpd %xmm1, %xmm1, %xmm1          // sum of the two doubles
    vaddsd %xmm5, %xmm1, %xmm1           // add scalar remainder
    vmovsd %xmm1, (%r8)                  // store q[i]

    // Advance pointers for next row
    add $8, %r8                          // q pointer
    add %r11, %rdx                       // A row pointer += stride
    add $8, %r10                         // r pointer

    dec %rsi
    jnz outer_loop

done:
    pop %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
.size bicg, .-bicg
