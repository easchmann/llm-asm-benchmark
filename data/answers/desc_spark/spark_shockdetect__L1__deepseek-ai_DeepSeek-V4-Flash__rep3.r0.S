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

    // rcx = 7 (stride per cell)
    movq    $7, %rcx

    // Allocate space for c array (n+2 doubles)
    leaq    2(%rdi), %rax           // n+2
    shlq    $3, %rax                // (n+2)*8 bytes
    subq    %rax, %rsp              // allocate stack space
    movq    %rsp, %r8               // r8 = base pointer to c array

    // Loop over j = -1 .. n to compute c[]
    // c[j] = sqrt(gamma[j] * p[j] / max(rho[j], tiny))
    // For cell j, q[7*(j+1)+3] = p, q[7*(j+1)+5] = gamma, q[7*(j+1)+0] = rho

    movq    $-1, %r9                // j
    leaq    -1(%rdi), %r10          // n-1 (last index to compute)
.loop_c:
    // Compute offset for cell j: 7*(j+1)
    leaq    1(%r9), %rax            // j+1
    imulq   %rcx, %rax              // 7*(j+1)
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

    // Store c
    movsd   %xmm2, (%r8,%r9,8)      // offsets in c: (j+1) if we use j directly (j from -1)

    // Increment j
    incq    %r9
    cmpq    %r10, %r9
    jle     .loop_c

    // Now the main loop over i = 0 .. n-1
    xorq    %r11, %r11              // i
.main_loop:
    cmpq    %rdi, %r11
    jge     .done

    // load p[i-1], p[i], p[i+1]
    // p offset in q = 7*(cell+1)*8 + 24
    leaq    -1(%r11), %rax          // i-1
    leaq    1(%r11), %rbx           // i+1

    // p[i-1]
    leaq    1(%rax), %rcx           // i-1 +1 = i
    imulq   %rcx, %rcx              // 7*(i)
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm1    // p[i-1]

    // p[i]
    leaq    1(%r11), %rcx
    imulq   %rcx, %rcx              // 7*(i+1)
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm2    // p[i]

    // p[i+1]
    leaq    1(%rbx), %rcx           // i+1 +1 = i+2
    imulq   %rcx, %rcx
    shlq    $3, %rcx
    movsd   24(%rsi,%rcx), %xmm3    // p[i+1]

    // pmin = min(p[i-1], p[i], p[i+1])
    minsd   %xmm2, %xmm1            // min(p[i-1], p[i])
    minsd   %xmm3, %xmm1            // min(..., p[i+1])
    movapd  %xmm1, %xmm4            // pmin

    // cmin = min(c[i-1], c[i], c[i+1])
    movsd   (%r8,%rax,8), %xmm5     // c[i-1] (rax = i-1, offset = (i-1+1)=i)
    movsd   (%r8,%r11,8), %xmm6     // c[i] (offset = i+1)
    movsd   (%r8,%rbx,8), %xmm7     // c[i+1] (offset = i+2)
    minsd   %xmm6, %xmm5
    minsd   %xmm7, %xmm5            // cmin

    // div = 0.5 * (u[i+1] - u[i-1])
    // u offset = 7*cell*8 + 8
    leaq    -1(%r11), %rcx          // i-1
    leaq    1(%r11), %rdx           // i+1
    leaq    1(%rcx), %r9            // i
    imulq   %r9, %r9                // 7*(i)
    shlq    $3, %r9
    movsd   8(%rsi,%r9), %xmm6      // u[i-1]

    leaq    1(%rdx), %r9            // i+2
    imulq   %r9, %r9                // 7*(i+2)
    shlq    $3, %r9
    movsd   8(%rsi,%r9), %xmm7      // u[i+1]

    subsd   %xmm6, %xmm7            // u[i+1] - u[i-1]
    mulsd   .half(%rip), %xmm7      // 0.5 * diff → div

    // grad = |0.5 * (p[i+1] - p[i-1])|
    // p[i+1] already in xmm3, p[i-1] in xmm1 originally (but xmm1 was pmin)
    // reload p[i-1]
    leaq    -1(%r11), %rcx
    leaq    1(%rcx), %r9            // i
    imulq   %r9, %r9
    shlq    $3, %r9
    movsd   24(%rsi,%r9), %xmm6     // p[i-1]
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
    xorpd   %xmm6, %xmm6            // zero (but we need negate different way)
    // Actually we need -0.1 * cmin
    movapd  .negabs(%rip), %xmm7
    andpd   %xmm6, %xmm7            // don't need, better use arithmetic
    // Let's use: negate by multiplication with -1
    movapd  .negone(%rip), %xmm7
    mulsd   %xmm7, %xmm6

    // div is in xmm7 (from earlier)
    comisd  %xmm6, %xmm7            // compare (div >= -0.1*cmin)
    jb      .set_zero

    // set shock[i] = 1
    movq    $1, (%rdx,%r11,8)
    jmp     .next

.set_zero:
    movq    $0, (%rdx,%r11,8)

.next:
    incq    %r11
    jmp     .main_loop

.done:
    // restore stack and registers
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
.negone:    .double -1.0
.absmask:   .quad 0x7FFFFFFFFFFFFFFF
