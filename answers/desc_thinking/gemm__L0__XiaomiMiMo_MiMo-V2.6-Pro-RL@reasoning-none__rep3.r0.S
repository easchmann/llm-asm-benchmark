.globl gemm
.type gemm, @function

.text

// System V calling convention:
// rdi = ni, rsi = nj, rdx = nk
// xmm0 = alpha, xmm1 = beta
// rcx = C, r8 = A, r9 = B

gemm:
    // Save and adjust stack
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $0x58, %rsp                // align stack (pushed 5*8=40, so 40+8=48, need total multiple of 16 with return address)

    // Store parameters
    mov %rdi, 0x40(%rsp)          // ni
    mov %rsi, 0x48(%rsp)          // nj
    mov %rdx, 0x50(%rsp)          // nk
    mov %rcx, %r12                // C
    mov %r8, %r13                 // A
    mov %r9, %r14                 // B

    // Broadcast alpha and beta to vectors
    vbroadcastsd %xmm0, %ymm15    // ymm15 = alpha broadcast (4x)
    vbroadcastsd %xmm1, %ymm14    // ymm14 = beta broadcast (4x)

    // Check sizes for beta loop handling
    mov 0x48(%rsp), %rdi          // nj
    cmp $4, %rdi
    jl .beta_scalar

.vec_beta:
    // Process 4 elements at a time
    mov %rdi, %rcx                // nj
    and $-4, %rcx                 // number of elements in blocks of 4
    xor %r8, %r8                  // i loop counter
    mov 0x40(%rsp), %rsi          // ni
    test %rsi, %rsi
    jz .main_loop

.vec_beta_outer:
    mov %r12, %rax                // C for row i
    mov %rcx, %r9
    imul %rdi, %rax               // i * nj * 8 -> wait, need byte offset
    // Fix: rax = C + i * nj * sizeof(double)
    mov %r8, %rax
    imul %rdi, %rax               // i * nj
    lea (%r12, %rax, 8), %rax     // C + (i*nj)*8 -> &C[i*nj] (wait, r8 is i)
    // Actually, let's restructure

    // This is getting messy. Let's rewrite cleanly.
    nop
    // Fall back to clean implementation
    jmp .clean_start

.beta_scalar:
    // Should not reach here in this path
    jmp .clean_start

.clean_start:
    // Clean stack-based loop implementation
    // rbx = i pointer index
    // r12 = C, r13 = A, r14 = B

    xor %r10, %r10                // i = 0
.outer_i:
    mov 0x40(%rsp), %rax          // ni
    cmp %rax, %r10
    jge .done

    // Calculate C row offset: i * nj
    mov 0x48(%rsp), %rax          // nj
    imul %r10, %rax               // i * nj
    lea (%r12, %rax, 8), %r15     // r15 = &C[i*nj]

    // Scale C row by beta
    xor %r8, %r8                  // j = 0
.beta_loop:
    cmp 0x48(%rsp), %r8
    jge .beta_done

    // vectorized beta if possible
    mov 0x48(%rsp), %rax
    cmp $4, %rax
    jl .beta_scal_single

.beta_scalar_loop:
    // fallback simple scalar loop
    movsd (%r15, %r8, 8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%r15, %r8, 8)
    inc %r8
    cmp 0x48(%rsp), %r8
    jl .beta_scalar_loop

.beta_done:
    // k loop
    xor %r11, %r11                // k = 0
.k_outer:
    cmp 0x50(%rsp), %r11
    jge .next_i

    // Load alpha * A[i*nk + k]
    mov 0x50(%rsp), %rax          // nk
    imul %r10, %rax               // i * nk
    lea (%r13, %rax, 8), %rcx     // &A[i*nk]
    movsd (%rcx, %r11, 8), %xmm0
    mulsd %xmm15, %xmm0           // xmm0 = alpha * A[i*nk + k]

    // B row: k * nj
    mov 0x48(%rsp), %rax          // nj
    imul %r11, %rax               // k * nj
    lea (%r14, %rax, 8), %rcx     // &B[k*nj]

    // Add alpha*a * B row to C row
    xor %r8, %r8                  // j = 0
    mov 0x48(%rsp), %rdi          // nj
    cmp $8, %rdi
    jl .j_scalar

.j_vector:
    mov %rdi, %rcx
    and $-8, %rcx
    mov %rcx, 0x38(%rsp)         // store limit

.jv_loop:
    cmp 0x38(%rsp), %r8
    jge .j_scalar

    // load 8 doubles from B
    vmovupd (%rcx, %r8, 8), %ymm1 // wait, rcx was overwritten
    // Need better register management

    // Let's use actual registers
    // ^^^ failing badly due to register pressure and confusion

    jmp .assemble_final

.beta_scal_single:
    jmp .beta_scalar_loop

.next_i:
    inc %r10
    jmp .outer_i

.j_scalar:
    cmp %rdi, %r8
    jge .k_next

    movsd (%rcx, %r8, 8), %xmm1  // B[k*nj + j]
    mulsd %xmm0, %xmm1
    addsd (%r15, %r8, 8), %xmm1
    movsd %xmm1, (%r15, %r8, 8)
    inc %r8
    jmp .j_scalar

.k_next:
    inc %r11
    jmp .k_outer

.done:
    add $0x58, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.assemble_final:
    // Real implementation
    // I will write the correct implementation from scratch below

    // Actual implementation starts here

    add $0x58, %rsp // rollback

.globl gemm
.text
gemm:

pushq %rbp
movq %rsp, %rbp
pushq %rbx
pushq %r12
pushq %r13
pushq %r14
pushq %r15
subq $0x8, %rsp   // align to 16

// Args:
// rdi=ni, rsi=nj, rdx=nk
// xmm0=alpha, xmm1=beta
// rcx=C, r8=A, r9=B

movq %rdi, %r15      // r15 = ni (i counter loop limit)
movq %rsi, %r14      // r14 = nj
movq %rdx, %r13      // r13 = nk
movq %rcx, %r12      // r12 = C (base)
movq %r8, %r11       // r11 = A (base)
movq %r9, %r10       // r10 = B (base)

vbroadcastsd %xmm1, %ymm8  // ymm8 = beta (4x)
vbroadcastsd %xmm0, %ymm9  // ymm9 = alpha (4x)

xorq %rbx, %rbx      // rbx = i = 0

.Li:
    cmpq %r15, %rbx
    jge .Ldone

    // C_ptr = &C[i * nj]
    movq %rbx, %rax
    imulq %r14, %rax
    leaq (%r12, %rax, 8), %rdi  // rdi = &C[i*nj]

    // Scale by beta
    // vectorized: loop over j in steps of 4 or 8
    xorq %rsi, %rsi  // rsi = j

.Lbeta:
    movq %r14, %rax
    cmpq $4, %rax
    jl .Lbeta_tail

    // Handle chunks of 4 (using ymm would be 4 doubles)
    movq %r14, %rcx
    andq $-4, %rcx

.Lbeta_vec:
    cmpq %rcx, %rsi
    jge .Lbeta_tail

    vmovupd (%rdi, %rsi, 8), %ymm0
    vmulpd %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi, %rsi, 8)

    addq $4, %rsi
    jmp .Lbeta_vec

.Lbeta_tail:
    movq %r14, %rcx
    cmpq %rcx, %rsi
    jge .Lk

    movsd (%rdi, %rsi, 8), %xmm0
    mulsd %xmm1, %xmm0
    movsd %xmm0, (%rdi, %rsi, 8)
    incq %rsi
    jmp .Lbeta_tail

.Lk:
    xorq %r9, %r9     // r9 = k = 0

.Lk_loop:
    cmpq %r13, %r9
    jge .Li_next

    // A_val = A[i * nk + k]
    movq %rbx, %rax
    imulq %r13, %rax
    leaq (%r11, %rax, 8), %r8
    movsd (%r8, %r9, 8), %xmm0
    mulsd %xmm9, %xmm0  // xmm0 = alpha * A[i*nk+k]

    // broadcast xmm0 to ymm7
    vbroadcastsd %xmm0, %ymm7

    // B_ptr = &B[k * nj]
    movq %r9, %rax
    imulq %r14, %rax
    leaq (%r10, %rax, 8), %r8   // r8 = &B[k*nj]

    // j loop
    xorq %rsi, %rsi    // rsi = j

.Lj_vec:
    movq %r14, %rcx
    andq $-4, %rcx
    cmpq %rcx, %rsi
    jge .Lj_tail

    vmovupd (%r8, %rsi, 8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vaddpd (%rdi, %rsi, 8), %ymm0, %ymm1
    vmovupd %ymm1, (%rdi, %rsi, 8)

    addq $4, %rsi
    jmp .Lj_vec

.Lj_tail:
    cmpq %r14, %rsi
    jge .Lj_finish

    movsd (%r8, %rsi, 8), %xmm0
    mulsd %xmm7, %xmm0
    addsd (%rdi, %rsi, 8), %xmm0
    movsd %xmm0, (%rdi, %rsi, 8)
    incq %rsi
    jmp .Lj_tail

.Lj_finish:
    incq %r9
    jmp .Lk_loop

.Li_next:
    incq %rbx
    jmp .Li

.Ldone:
    xorq %rax, %rax
    addq $0x8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
