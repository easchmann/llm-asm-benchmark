    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

spark_shockdetect:
    push   %rbp
    mov    %rsp, %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r15        // n
    mov    %rsi, %r13        // q
    mov    %rdx, %r14        // shock
    movsd  %xmm0, %xmm15     // tiny

    // Constants
    mov    $0x3FE0000000000000, %rax
    movq   %rax, %xmm12      // 0.5
    mov    $0xBFB999999999999A, %rax
    movq   %rax, %xmm13      // -0.1

    xor    %eax, %eax        // i = 0

.Lloop:
    cmp    %r15, %rax
    jge    .Lend

    // Compute q pointers
    mov    %rax, %rcx        // i
    
    // cell i-1: offset = 7*i
    lea    (%rcx), %rdx
    imul   $7, %rdx, %rdx
    lea    (%r13,%rdx,8), %r8  // q_i_minus_1

    // cell i: offset = 7*(i+1)
    lea    1(%rcx), %rdx
    imul   $7, %rdx, %rdx
    lea    (%r13,%rdx,8), %r9  // q_i

    // cell i+1: offset = 7*(i+2)
    lea    2(%rcx), %rdx
    imul   $7, %rdx, %rdx
    lea    (%r13,%rdx,8), %r10 // q_i_plus_1

    // Load pressures: p_im1, p_i, p_ip1
    movsd  4*8(%r8), %xmm0   // p_im1
    movsd  4*8(%r9), %xmm1   // p_i
    movsd  4*8(%r10), %xmm2  // p_ip1

    // Condition 1: |p_ip1 - p_im1| >= min(p_im1, p_i, p_ip1)
    subsd  %xmm0, %xmm2      // p_ip1 - p_im1
    movapd %xmm2, %xmm3
    andpd  .Labsmask(%rip), %xmm3  // abs

    // min of three pressures
    movapd %xmm0, %xmm4
    minsd  %xmm1, %xmm4
    minsd  4*8(%r10), %xmm4  // need to reload p_ip1 since xmm2 was clobbered

    comisd %xmm4, %xmm3
    jb     .Lnot_shock       // if absdiff < min, condition1 fails

    // Condition 2: 0.5*(u_ip1 - u_im1) <= -0.1 * min_c
    movsd  1*8(%r8), %xmm0   // u_im1
    movsd  1*8(%r10), %xmm1  // u_ip1
    subsd  %xmm0, %xmm1      // du
    mulsd  %xmm12, %xmm1     // 0.5*du

    // Compute sound speeds
    // Cell i-1
    movsd  0*8(%r8), %xmm2   // rho_im1
    maxsd  %xmm15, %xmm2
    movsd  5*8(%r8), %xmm3   // gamma_im1
    mulsd  4*8(%r8), %xmm3   // gamma*pressure
    divsd  %xmm2, %xmm3
    sqrtsd %xmm3, %xmm3      // c_im1

    // Cell i
    movsd  0*8(%r9), %xmm4
    maxsd  %xmm15, %xmm4
    movsd  5*8(%r9), %xmm5
    mulsd  4*8(%r9), %xmm5
    divsd  %xmm4, %xmm5
    sqrtsd %xmm5, %xmm5      // c_i

    // Cell i+1
    movsd  0*8(%r10), %xmm6
    maxsd  %xmm15, %xmm6
    movsd  5*8(%r10), %xmm7
    mulsd  4*8(%r10), %xmm7
    divsd  %xmm6, %xmm7
    sqrtsd %xmm7, %xmm7      // c_ip1

    // min c
    movapd %xmm3, %xmm8
    minsd  %xmm5, %xmm8
    minsd  %xmm7, %xmm8

    mulsd  %xmm13, %xmm8     // -0.1 * min_c

    comisd %xmm8, %xmm1      // compare 0.5*du with -0.1*min_c
    jbe    .Lshock
    jmp    .Lnot_shock

.Lshock:
    movq   $1, (%r14,%rax,8)
    jmp    .Lnext

.Lnot_shock:
    movq   $0, (%r14,%rax,8)

.Lnext:
    inc    %rax
    jmp    .Lloop

.Lend:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret

.size spark_shockdetect, .-spark_shockdetect

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000
