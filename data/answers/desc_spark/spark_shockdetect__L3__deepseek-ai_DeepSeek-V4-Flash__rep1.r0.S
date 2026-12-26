/* spark_shockdetect.S */

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function

// void spark_shockdetect(long n, const double *q, double tiny, long *shock)
// rdi = n, rsi = q, xmm0 = tiny, rdx = shock

spark_shockdetect:
    push   %rbp
    mov    %rsp, %rbp

    // Save callee-saved registers we use
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    // n is in rdi, q in rsi, shock in rdx
    // tiny is in xmm0

    xor    %eax, %eax                // i = 0
    mov    %rdi, %r15                // n
    mov    %rsi, %r13                // q
    mov    %rdx, %r14                // shock

    // Preload tiny into xmm15
    movsd  %xmm0, %xmm15

    // Constants we need:
    // 0.5 in xmm12
    mov    $0x3FE0000000000000, %rax
    movq   %rax, %xmm12
    // 0.1 in xmm13
    mov    $0x3FB999999999999A, %rax
    movq   %rax, %xmm13
    // -0.1 in xmm14
    mov    $0xBFB999999999999A, %rax
    movq   %rax, %xmm14

    // Main loop over i = 0 .. n-1
.Lloop:
    cmp    %r15, %rax
    jge    .Lend

    // Compute pointers to cell i-1, i, i+1 in q
    // q[7*(idx+1)] because cell -1 is at q[0]
    lea    (%rax), %rcx              // i
    lea    -1(%rcx), %r8             // i-1
    lea    1(%rcx), %r9              // i+1
    // Index for q: (idx+1)*7 doubles
    lea    1(%r8), %r10              // (i-1)+1 = i
    imul   $7, %r10, %r10
    lea    (%r13,%r10,8), %r10       // &q[7*(i+0)]  (cell i-1)

    lea    2(%r8), %r11              // (i-1)+2 = i+1? Actually careful:
    // Better to compute separately:

    // cell i-1
    lea    1(%r8), %r10
    imul   $7, %r10, %r10
    lea    (%r13,%r10,8), %r10

    // cell i
    lea    1(%rcx), %r11
    imul   $7, %r11, %r11
    lea    (%r13,%r11,8), %r11

    // cell i+1
    lea    1(%r9), %r12
    imul   $7, %r12, %r12
    lea    (%r13,%r12,8), %r12

    // Load pressures: p_im1, p_i, p_ip1
    movsd  4*8(%r10), %xmm0          // pressure cell i-1 (offset 4 doubles)
    movsd  4*8(%r11), %xmm1          // pressure cell i
    movsd  4*8(%r12), %xmm2          // pressure cell i+1

    // Condition 1: |p_{i+1} - p_{i-1}| * 0.5 >= 0.5 * min(p_im1, p_i, p_ip1)
    // Equivalent to |p_{i+1} - p_{i-1}| >= min(p_im1, p_i, p_ip1)
    // Because 0.5 cancels.
    subsd  %xmm0, %xmm2              // p_{i+1} - p_{i-1}
    movapd %xmm2, %xmm3
    andpd  .Labsmask(%rip), %xmm3    // absolute value
    // min of three
    movapd %xmm0, %xmm4
    minsd  %xmm1, %xmm4
    minsd  %xmm2, %xmm4
    // Compare: if absdiff >= min  -> condition1 true
    cmpnle %xmm4, %xmm3              // xmm3 > xmm4? (since >=) -> use not less
    movq   %xmm3, %rbx               // 0 or -1
    test   %rbx, %rbx
    je     .Lnot_shock

    // Condition 2:
    // half x-velocity diff: 0.5*(u_{i+1} - u_{i-1}) <= -0.1 * min(c_im1, c_i, c_ip1)
    // where c = sqrt(gamma * pressure / rho), rho = max(rho, tiny)

    // Load x-velocity (offset 1)
    movsd  1*8(%r10), %xmm0          // u_im1
    movsd  1*8(%r12), %xmm1          // u_ip1
    subsd  %xmm0, %xmm1              // u_{i+1} - u_{i-1}
    mulsd  %xmm12, %xmm1             // *0.5

    // Compute sound speeds for three cells
    // c = sqrt(gamma * p / rho_adj)
    // rho_adj = max(rho, tiny)

    // Cell i-1
    movsd  0*8(%r10), %xmm2          // rho
    maxsd  %xmm15, %xmm2             // rho_adj
    movsd  5*8(%r10), %xmm3          // gamma
    mulsd  4*8(%r10), %xmm3          // gamma * p
    divsd  %xmm2, %xmm3
    sqrtsd %xmm3, %xmm3              // c_im1

    // Cell i
    movsd  0*8(%r11), %xmm4
    maxsd  %xmm15, %xmm4
    movsd  5*8(%r11), %xmm5
    mulsd  4*8(%r11), %xmm5
    divsd  %xmm4, %xmm5
    sqrtsd %xmm5, %xmm5              // c_i

    // Cell i+1
    movsd  0*8(%r12), %xmm6
    maxsd  %xmm15, %xmm6
    movsd  5*8(%r12), %xmm7
    mulsd  4*8(%r12), %xmm7
    divsd  %xmm6, %xmm7
    sqrtsd %xmm7, %xmm7              // c_ip1

    // min of c_im1, c_i, c_ip1
    movapd %xmm3, %xmm8
    minsd  %xmm5, %xmm8
    minsd  %xmm7, %xmm8

    // multiply by -0.1
    mulsd  %xmm14, %xmm8             // -0.1 * min_c

    // Compare: if 0.5*(du) <= -0.1*min_c -> condition2 true
    cmpnle %xmm8, %xmm1              // xmm1 > xmm8? (i.e., xmm1 <= xmm8)? Actually cmpnle means !(xmm1 <= xmm8)
    // We need <=, so use comisd and set accordingly.
    // Better: check if xmm1 <= xmm8
    movapd %xmm1, %xmm9
    subsd  %xmm8, %xmm9
    // Check sign: use ucomisd
    ucomisd %xmm8, %xmm1            // sets flags for xmm1 compared to xmm8
    jbe    .Lboth_conditions_met    // if xmm1 <= xmm8 (CF=1 or ZF=1)

    jmp    .Lnot_shock

.Lboth_conditions_met:
    movq   $1, (%r14,%rax,8)
    jmp    .Lnext

.Lnot_shock:
    movq   $0, (%r14,%rax,8)

.Lnext:
    inc    %rax
    jmp    .Lloop

.Lend:
    // Restore callee-saved registers
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    leave
    ret

.section .rodata
.align 16
.Labsmask:
    .quad 0x7FFFFFFFFFFFFFFF
    .quad 0x0000000000000000

.size spark_shockdetect, .-spark_shockdetect
