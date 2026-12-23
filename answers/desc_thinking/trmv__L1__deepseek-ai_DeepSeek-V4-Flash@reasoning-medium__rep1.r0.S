.section .text
.globl trmv
.type trmv, @function

// void trmv(long n, const double *L, const double *x, double *y)
// L is row-major, lower triangular (including diagonal), entries above ignored.

trmv:
    // rdi = n, rsi = L, rdx = x, rcx = y
    xorl %r8d, %r8d               // i = 0

.L_row_loop:
    cmpq %rdi, %r8                // if i >= n, done
    jge .L_done

    // compute row_base = L + i*n*8
    movq %rdi, %r11
    imulq %r8, %r11               // r11 = i * n
    leaq (%rsi, %r11, 8), %r10    // r10 = &L[i][0]

    xorl %r9d, %r9d               // j = 0
    vxorpd %ymm0, %ymm0, %ymm0    // acc = 0 (ymm0)

    // If i+1 < 4, skip vector loop
    leaq 1(%r8), %rax             // rax = i+1
    cmpq $4, %rax
    jl .L_scalar_tail

    // Vector loop: while j <= i-3
    movq %r8, %rax
    subq $3, %rax                 // rax = i-3

.L_vector_loop:
    cmpq %rax, %r9                // if j > i-3, exit
    jg .L_end_vector

    vmovupd (%r10, %r9, 8), %ymm1 // load 4 L values
    vmovupd (%rdx, %r9, 8), %ymm2 // load 4 x values
    vmulpd %ymm1, %ymm2, %ymm3    // product
    vaddpd %ymm3, %ymm0, %ymm0    // acc += product
    addq $4, %r9
    jmp .L_vector_loop

.L_end_vector:
    // Reduce ymm0 to scalar: acc = a0+a1+a2+a3
    vextractf128 $1, %ymm0, %xmm1 // xmm1 = [a2,a3]
    vaddpd %xmm0, %xmm1, %xmm0    // xmm0 = [a0+a2, a1+a3]
    vhaddpd %xmm0, %xmm0, %xmm0   // xmm0[0] = total

.L_scalar_tail:
    // Handle remaining elements: while j <= i
    cmpq %r8, %r9
    jg .L_store_y

    vmovsd (%r10, %r9, 8), %xmm1  // L[i][j]
    vmulsd (%rdx, %r9, 8), %xmm1, %xmm2 // L*x
    vaddsd %xmm2, %xmm0, %xmm0
    incq %r9
    jmp .L_scalar_tail

.L_store_y:
    vmovsd %xmm0, (%rcx, %r8, 8)  // y[i] = sum
    incq %r8
    jmp .L_row_loop

.L_done:
    vzeroupper
    ret

.size trmv, .-trmv
