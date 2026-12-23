.text
.globl syrk
.type syrk, @function

syrk:
    // Save callee-saved registers
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub $16, %rsp               // space for alpha and beta

    // Store alpha and beta on stack
    movsd %xmm0, (%rsp)         // alpha
    movsd %xmm1, 8(%rsp)        // beta

    // Move parameters to callee-saved registers
    mov %rdi, %r8               // n
    mov %rsi, %r9               // m
    mov %rdx, %r10              // C
    mov %rcx, %r11              // A

    // Outer loop: i = 0 .. n-1
    xorl %ebx, %ebx             // i = 0
.Li_loop:
    cmp %r8, %rbx
    jge .Lend

    // rowC_i = C + i * n * 8
    mov %rbx, %rax
    imul %r8, %rax              // i*n
    lea (%r10,%rax,8), %r14     // r14 = C[i]

    // rowA_i = A + i * m * 8
    mov %rbx, %rax
    imul %r9, %rax              // i*m
    lea (%r11,%rax,8), %r13     // r13 = A[i]

    // Inner loop: j = 0 .. i
    xorl %r12d, %r12d           // j = 0
.Lj_loop:
    cmp %rbx, %r12
    jg .Lnext_i

    // rowA_j = A + j * m * 8
    mov %r12, %rax
    imul %r9, %rax              // j*m
    lea (%r11,%rax,8), %r15     // r15 = A[j]

    // -----------------------------------------------------------------
    // Compute dot = sum_{k=0}^{m-1} A[i][k] * A[j][k]
    // -----------------------------------------------------------------
    vxorpd %ymm0, %ymm0, %ymm0  // vector accumulator = 0
    vxorpd %xmm3, %xmm3, %xmm3  // scalar remainder accumulator = 0
    xorl %ebp, %ebp             // k = 0

    // If m < 4, skip vectorized loop
    cmp $4, %r9
    jl .Lskip_vec

    // Vector loop: while (k+4 <= m)
.Lvec_loop:
    vmovupd (%r13,%rbp,8), %ymm1    // load A[i][k..k+3]
    vmovupd (%r15,%rbp,8), %ymm2    // load A[j][k..k+3]
    vmulpd %ymm2, %ymm1, %ymm1      // product
    vaddpd %ymm1, %ymm0, %ymm0      // accumulate
    add $4, %rbp                    // k += 4
    lea 4(%rbp), %rax
    cmp %r9, %rax
    jle .Lvec_loop

    // Reduce vector accumulator (ymm0) to scalar (xmm4)
    vmovapd %ymm0, %ymm1
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm2   // high lane -> low lane
    vaddpd %ymm2, %ymm1, %ymm0              // ymm0 = low + high (2 doubles)
    vmovapd %xmm0, %xmm4                    // low 128 bits -> xmm4
    vpermilpd $0x01, %xmm4, %xmm5           // swap two doubles
    vaddpd %xmm5, %xmm4, %xmm4              // xmm4[0] = sum of 4 doubles
    jmp .Lcont

.Lskip_vec:
    vxorpd %xmm4, %xmm4, %xmm4
.Lcont:

    // Scalar remainder loop: while (k < m)
.Lscalar_loop:
    cmp %r9, %rbp
    jge .Ldone_scalar
    vmovsd (%r13,%rbp,8), %xmm1
    vmovsd (%r15,%rbp,8), %xmm2
    vmulsd %xmm2, %xmm1, %xmm1
    vaddsd %xmm1, %xmm3, %xmm3
    inc %rbp
    jmp .Lscalar_loop
.Ldone_scalar:

    // dot = vector_sum + scalar_sum
    vaddsd %xmm4, %xmm3, %xmm0

    // C[i][j] = beta * C[i][j] + alpha * dot
    movsd (%rsp), %xmm1         // alpha
    movsd 8(%rsp), %xmm2        // beta
    mulsd %xmm0, %xmm1          // alpha * dot
    movsd (%r14,%r12,8), %xmm3  // C[i][j]
    mulsd %xmm2, %xmm3          // beta * C[i][j]
    addsd %xmm3, %xmm1          // final
    movsd %xmm1, (%r14,%r12,8)  // store result

    inc %r12                    // ++j
    jmp .Lj_loop

.Lnext_i:
    inc %rbx                    // ++i
    jmp .Li_loop

.Lend:
    vzeroupper
    // Epilogue
    add $16, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    pop %rbx
    ret

.size syrk, .-syrk
