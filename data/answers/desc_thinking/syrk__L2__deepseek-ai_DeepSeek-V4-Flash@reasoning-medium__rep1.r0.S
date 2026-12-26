/* call-id: 274773 */
.section .text
.globl syrk
.type syrk, @function

syrk:
    // Save callee-saved registers
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // Load arguments into callee-saved registers
    movq %rdi, %r12      // r12 = n
    movq %rsi, %r13      // r13 = m
    movq %rdx, %r14      // r14 = C
    movq %rcx, %r15      // r15 = A

    // Broadcast alpha and beta to all lanes of ymm2 and ymm3
    vbroadcastsd %xmm0, %ymm2   // ymm2 = alpha, alpha, alpha, alpha
    vbroadcastsd %xmm1, %ymm3   // ymm3 = beta, beta, beta, beta

    // Outer loop over i (row index of C and A)
    xorl %r8d, %r8d             // i = 0
.Li_loop:
    cmpq %r12, %r8
    jge .Ldone                  // if i >= n, finish

    // Compute row_i = A + i*m*8
    movq %r8, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %r9      // r9 = A + i*m*8

    // Inner loop over j from 0 to i (only lower triangle)
    xorl %r10d, %r10d           // j = 0
.Lj_loop:
    cmpq %r8, %r10
    jl .Lnext_i                 // if i < j, exit j-loop (j > i)

    // Compute row_j = A + j*m*8
    movq %r10, %rax
    imulq %r13, %rax
    shlq $3, %rax
    leaq (%r15,%rax), %rbx     // rbx = A + j*m*8

    // Compute C_addr = C + (i*n + j)*8
    movq %r8, %rax
    imulq %r12, %rax            // i*n
    addq %r10, %rax             // i*n + j
    shlq $3, %rax
    leaq (%r14,%rax), %rbp     // rbp = &C[i*n + j]

    // ---- Compute dot product of row_i and row_j ----
    vxorps %ymm4, %ymm4, %ymm4  // ymm4 = 0 (vector accumulator)
    vxorpd %xmm7, %xmm7, %xmm7  // xmm7 = 0 (scalar remainder accumulator)
    xorl %r11d, %r11d           // k = 0

    // Vector loop processing 4 doubles per iteration
    cmpq $4, %r13
    jl .Lno_vec                 // if m < 4, skip vector loop
    movq %r13, %rdi
    subq $3, %rdi               // rdi = m - 3 (last possible vector start)
.Lvec_loop:
    vmovupd (%r9,%r11,8), %ymm5
    vmovupd (%rbx,%r11,8), %ymm6
    vmulpd %ymm6, %ymm5, %ymm5
    vaddpd %ymm5, %ymm4, %ymm4
    addq $4, %r11
    cmpq %rdi, %r11
    jl .Lvec_loop

.Lno_vec:
    // Scalar remainder loop for remaining elements
.Lrem_loop:
    cmpq %r13, %r11
    jge .Ldot_done
    vmovsd (%r9,%r11,8), %xmm5
    vmovsd (%rbx,%r11,8), %xmm6
    vmulsd %xmm6, %xmm5, %xmm5
    vaddsd %xmm5, %xmm7, %xmm7  // accumulate in scalar
    incq %r11
    jmp .Lrem_loop

.Ldot_done:
    // Horizontal sum of vector accumulator
    vextractf128 $1, %ymm4, %xmm5   // xmm5 = [s2, s3]
    vaddpd %xmm5, %xmm4, %xmm4      // xmm4 = [s0+s2, s1+s3]
    vunpckhpd %xmm4, %xmm4, %xmm5   // xmm5 = [s1+s3, s1+s3]
    vaddsd %xmm5, %xmm4, %xmm4      // xmm4 = (s0+s2)+(s1+s3)
    vaddsd %xmm7, %xmm4, %xmm4      // add scalar remainder -> total dot product

    // ---- Update C = alpha * dot + beta * C ----
    vmovsd (%rbp), %xmm6            // load C[i*n+j]
    vmulsd %xmm3, %xmm6, %xmm6      // beta * C
    vmulsd %xmm2, %xmm4, %xmm4      // alpha * dot
    vaddsd %xmm6, %xmm4, %xmm4      // alpha*dot + beta*C
    vmovsd %xmm4, (%rbp)            // store result

    // Next j
    incq %r10
    jmp .Lj_loop

.Lnext_i:
    // Next i
    incq %r8
    jmp .Li_loop

.Ldone:
    vzeroupper                       // clear upper ymm bits (avoid AVX–SSE penalty)
    // Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret

.size syrk, .-syrk
