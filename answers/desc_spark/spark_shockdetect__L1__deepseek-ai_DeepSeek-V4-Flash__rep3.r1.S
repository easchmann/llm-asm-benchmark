    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

// void spark_shockdetect(long n, const double *q, double tiny, long *shock)
// rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    // Save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Allocate space for c array (n+2 doubles)
    leaq    2(%rdi), %rax           // n+2
    shlq    $3, %rax                // (n+2)*8 bytes
    subq    %rax, %rsp              // allocate stack space
    movq    %rsp, %r8               // r8 = base pointer to c array

    // Loop over j = -1 .. n to compute c[]
    // c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    movq    $-1, %r9                // j
    leaq    -1(%rdi), %r10          // n-1 (last index to compute)
.loop_c:
    // Compute offset for cell j: q[7*(j+1)+v]
    leaq    1(%r9), %rax            // j+1
    imulq   $7, %rax, %rax          // 7*(j+1)
    shlq    $3, %rax                // *8 to get byte offset

    // Load rho, p, gamma
    movsd   (%rsi,%rax), %xmm1      // rho
    movsd   24(%rsi,%rax), %xmm2    // p   (offset 3*8=24)
    movsd   40(%rsi,%rax), %xmm3    // gamma (offset 5*8=40)

    // Compute max(rho, tiny)
    comisd  %xmm0, %xmm1
    jbe     .use_tiny
    movapd  %xmm1, %xmm4
    jmp     .rho_ready
.use_tiny:
    movapd  %xmm0, %xmm4
.rho_ready:

    // gamma * p
    mulsd   %xmm3, %xmm2            // gamma*p

    // Divide by rho_max
    divsd   %xmm4, %xmm2

    // sqrt
    sqrtsd  %xmm2, %xmm2

    // Store c - adjust index: store at offset (j+1) in c array
    leaq    1(%r9), %rax            // j+1
    movsd   %xmm2, (%r8,%rax,8)

    // Increment j
    incq    %r9
    cmpq    %r10, %r9
    jle     .loop_c

    // Main loop over i = 0 .. n-1
    xorq    %r11, %r11              // i
.main_loop:
    cmpq    %rdi, %r11
    jge     .done

    // Load p[i-1], p[i], p[i+1]
    leaq    -1(%r11), %rax          // i-1
    leaq    1(%r11), %rbx           // i+1

    // p[i-1] - q[7*(i-1+1)+3]
    leaq    (%rax), %rcx            // i-1
    addq    $1, %rcx                // i
    imulq   $7, %rcx, %rcx          // 7*i
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm1    // p[i-1]

    // p[i] - q[7*(i+1)+3]
    leaq    1(%r11), %rcx           // i+1
    imulq   $7, %rcx, %rcx          // 7*(i+1)
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm2    // p[i]

    // p[i+1] - q[7*(i+2)+3]
    leaq    2(%r11), %rcx           // i+2
    imulq   $7, %rcx, %rcx          // 7*(i+2)
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm3    // p[i+1]

    // pmin = min(p[i-1], p[i], p[i+1])
    minsd   %xmm2, %xmm1            // min(p[i-1], p[i])
    minsd   %xmm3, %xmm1            // min(..., p[i+1])
    movapd  %xmm1, %xmm4            // pmin

    // cmin = min(c[i-1], c[i], c[i+1])
    // c array indexed by cell+1
    leaq    (%rax), %rcx            // i-1
    addq    $1, %rcx                // i (since c[i-1] is at offset (i-1)+1 = i)
    movsd   (%r8,%rcx,8), %xmm5     // c[i-1]
    leaq    2(%r11), %rcx           // i+2 (c[i] is at offset i+1)
    movsd   (%r8,%rcx,8), %xmm6     // c[i]
    leaq    3(%r11), %rcx           // i+3 (c[i+1] is at offset i+2)
    movsd   (%r8,%rcx,8), %xmm7     // c[i+1]
    minsd   %xmm6, %xmm5
    minsd   %xmm7, %xmm5            // cmin

    // div = 0.5 * (u[i+1] - u[i-1])
    // u[i-1] - q[7*(i-1+1)+1]
    leaq    (%rax), %rcx            // i-1
    addq    $1, %rcx                // i
    imulq   $7, %rcx, %rcx          // 7*i
    shlq    $3, %rcx
    movsd   8(%rsi,%rcx), %xmm6     // u[i-1]

    // u[i+1] - q[7*(i+2)+1]
    leaq    2(%r11), %rcx           // i+2
    imulq   $7, %rcx, %rcx          // 7*(i+2)
    shlq    $3, %rcx
    movsd   8(%rsi,%rcx), %xmm7     // u[i+1]

    subsd   %xmm6, %xmm7            // u[i+1] - u[i-1]
    mulsd   .half(%rip), %xmm7      // 0.5 * diff → div (keep in xmm7)

    // grad = |0.5 * (p[i+1] - p[i-1])|
    // reload p[i-1] - we still have p[i+1] in xmm3
    leaq    (%rax), %rcx            // i-1
    addq    $1, %rcx                // i
    imulq   $7, %rcx, %rcx          // 7*i
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm6    // p[i-1]
    subsd   %xmm6, %xmm3            // p[i+1] - p[i-1]
    mulsd   .half(%rip), %xmm3      // 0.5 *
    andpd   .absmask(%rip), %xmm3   // | |

    // Compare: grad >= 0.5 * pmin ?
    movapd  %xmm4, %xmm6
    mulsd   .half(%rip), %xmm6      // 0.5 * pmin
    comisd  %xmm6, %xmm3
    jb      .set_zero

    // Compare: -(0.1 * cmin) >= div ?
    movapd  %xmm5, %xmm6
    mulsd   .point1(%rip), %xmm6    // 0.1 * cmin
    xorpd   %xmm6, %xmm6            // zero
    negsd   %xmm6                   // negate - but we need to negate the product
    // Better approach: multiply by -0.1
    movapd  %xmm5, %xmm6
    mulsd   .negpoint1(%rip), %xmm6 // -0.1 * cmin

    // Compare: div >= -0.1*cmin  (i.e., -0.1*cmin >= div)
    comisd  %xmm6, %xmm7            // compare div vs -0.1*cmin
    jb      .set_zero

    // Set shock[i] = 1
    movq    $1, (%rdx,%r11,8)
    jmp     .next

.set_zero:
    movq    $0, (%rdx,%r11,8)

.next:
    incq    %r11
    jmp     .main_loop

.done:
    // Restore stack and registers
    movq    %rbp, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .rodata
.align 8
.half:      .double 0.5
.point1:    .double 0.1
.negpoint1: .double -0.1
.absmask:   .quad 0x7FFFFFFFFFFFFFFF
