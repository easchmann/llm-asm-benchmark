/* x86-64 AT&T syntax, SSE2/AVX/AVX2, no AVX-512.
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * Each outer step:
 *   for i in [1, n-2]: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *   for i in [1, n-2]: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Let m = n-2 be the number of interior points and k = i-1 (k in [0, m-1]).
 * Both inner loops have no loop-carried dependency (B is written while only
 * reading A, and A is written while only reading B), so each of them can be
 * vectorized freely with AVX (4 doubles per iteration).
 */

    .section .rodata
    .align 32
third:
    .double 0.3333333333333333

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    push   %r12
    push   %r13

    mov    %rdi, %r8        # r8  = tsteps
    mov    %rsi, %r9        # r9  = n
    mov    %rdx, %r10       # r10 = A
    mov    %rcx, %r11       # r11 = B

    lea    -2(%r9), %r12    # r12 = m = n - 2  (number of interior points)
    test   %r12, %r12
    jle    .Ldone

    vbroadcastsd third(%rip), %ymm0   # ymm0 = {1/3, 1/3, 1/3, 1/3}

.Louter:
    test   %r8, %r8
    jle    .Ldone

    /* ---- B[k+1] = (A[k] + A[k+1] + A[k+2]) / 3, for k in [0, m-1] ---- */
    xor    %rax, %rax
    mov    %r12, %r13
    sub    $4, %r13
    jl     .LscalarB

.LvecB:
    cmp    %r13, %rax
    jg     .LscalarB
    vmovupd   (%r10,%rax,8), %ymm1      # A[k   .. k+3]
    vmovupd  8(%r10,%rax,8), %ymm2      # A[k+1 .. k+4]
    vmovupd 16(%r10,%rax,8), %ymm3      # A[k+2 .. k+5]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%r11,%rax,8)       # B[k+1 .. k+4]
    add    $4, %rax
    jmp    .LvecB

.LscalarB:
    cmp    %r12, %rax
    jge    .LdoneB
    vmovsd   (%r10,%rax,8), %xmm1
    vaddsd  8(%r10,%rax,8), %xmm1, %xmm1
    vaddsd 16(%r10,%rax,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r11,%rax,8)
    inc    %rax
    jmp    .LscalarB
.LdoneB:

    /* ---- A[k+1] = (B[k] + B[k+1] + B[k+2]) / 3, for k in [0, m-1] ---- */
    xor    %rax, %rax
    mov    %r12, %r13
    sub    $4, %r13
    jl     .LscalarA

.LvecA:
    cmp    %r13, %rax
    jg     .LscalarA
    vmovupd   (%r11,%rax,8), %ymm1      # B[k   .. k+3]
    vmovupd  8(%r11,%rax,8), %ymm2      # B[k+1 .. k+4]
    vmovupd 16(%r11,%rax,8), %ymm3      # B[k+2 .. k+5]
    vaddpd %ymm2, %ymm1, %ymm1
    vaddpd %ymm3, %ymm1, %ymm1
    vmulpd %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, 8(%r10,%rax,8)       # A[k+1 .. k+4]
    add    $4, %rax
    jmp    .LvecA

.LscalarA:
    cmp    %r12, %rax
    jge    .LdoneA
    vmovsd   (%r11,%rax,8), %xmm1
    vaddsd  8(%r11,%rax,8), %xmm1, %xmm1
    vaddsd 16(%r11,%rax,8), %xmm1, %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, 8(%r10,%rax,8)
    inc    %rax
    jmp    .LscalarA
.LdoneA:

    dec    %r8
    jmp    .Louter

.Ldone:
    vzeroupper
    pop    %r13
    pop    %r12
    ret
    .size jacobi1d, .-jacobi1d
