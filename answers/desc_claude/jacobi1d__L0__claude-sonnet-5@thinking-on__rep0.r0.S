/* x86-64 AT&T syntax, SSE2/AVX/AVX2 allowed, no AVX-512.
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0;
 * }
 */

    .section .rodata
    .align 32
.Lthree_vec:
    .double 3.0, 3.0, 3.0, 3.0
.Lthree_scalar:
    .double 3.0

    .text
    .globl jacobi1d
    .type jacobi1d, @function
jacobi1d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r15          # r15 = tsteps
    mov %rsi, %r14          # r14 = n
    mov %rdx, %r12          # r12 = A
    mov %rcx, %r13          # r13 = B

    test %r15, %r15
    jle .Ldone

    mov %r14, %r11
    sub $2, %r11            # r11 = m = n - 2  (number of interior elements)
    mov %r11, %r10
    shr $2, %r10            # r10 = vector_count (groups of 4)
    mov %r11, %r9
    and $3, %r9             # r9  = tail_count (0..3)

    vmovapd .Lthree_vec(%rip), %ymm3
    movsd   .Lthree_scalar(%rip), %xmm4

.Louter:
    # ---------------- B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ----------------
    test %r10, %r10
    jz .Lskip_vec1
    mov $1, %rax
    mov %r10, %rcx
.Lvec1:
    vmovupd -8(%r12,%rax,8), %ymm0
    vmovupd   (%r12,%rax,8), %ymm1
    vmovupd  8(%r12,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    add $4, %rax
    dec %rcx
    jnz .Lvec1
    jmp .Lafter_vec1
.Lskip_vec1:
    mov $1, %rax
.Lafter_vec1:
    mov %r9, %rcx
    test %rcx, %rcx
    jz .Lskip_tail1
.Lstail1:
    movsd -8(%r12,%rax,8), %xmm0
    addsd   (%r12,%rax,8), %xmm0
    addsd  8(%r12,%rax,8), %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%r13,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lstail1
.Lskip_tail1:

    # ---------------- A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ----------------
    test %r10, %r10
    jz .Lskip_vec2
    mov $1, %rax
    mov %r10, %rcx
.Lvec2:
    vmovupd -8(%r13,%rax,8), %ymm0
    vmovupd   (%r13,%rax,8), %ymm1
    vmovupd  8(%r13,%rax,8), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vdivpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)
    add $4, %rax
    dec %rcx
    jnz .Lvec2
    jmp .Lafter_vec2
.Lskip_vec2:
    mov $1, %rax
.Lafter_vec2:
    mov %r9, %rcx
    test %rcx, %rcx
    jz .Lskip_tail2
.Lstail2:
    movsd -8(%r13,%rax,8), %xmm0
    addsd   (%r13,%rax,8), %xmm0
    addsd  8(%r13,%rax,8), %xmm0
    divsd %xmm4, %xmm0
    movsd %xmm0, (%r12,%rax,8)
    inc %rax
    dec %rcx
    jnz .Lstail2
.Lskip_tail2:

    dec %r15
    jnz .Louter

.Ldone:
    vzeroupper
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

    .size jacobi1d, .-jacobi1d
