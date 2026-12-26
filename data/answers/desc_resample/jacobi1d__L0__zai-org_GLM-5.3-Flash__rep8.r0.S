# jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU assembler, AT&T syntax.
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for (t = 0; t < tsteps; t++) {
#     for (i = 1; i <= n-2; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
#     for (i = 1; i <= n-2; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
# }
#
# Vectorized with AVX (4 doubles per iteration). B[0], B[n-1], A[0], A[n-1]
# are left untouched (vector loop covers i < n-4, i.e. writes i..i+3 <= n-2;
# a scalar loop mops up the tail).

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rbx              # rbx = remaining tsteps
    mov     %rsi, %r12              # r12 = n
    mov     %rdx, %r13              # r13 = A
    mov     %rcx, %r14              # r14 = B

    # ymm3/xmm3 = {3.0 x4} (low lane used by scalar path as well)
    vbroadcastsd const3(%rip), %ymm3

.Ltime_loop:
    # bounds recomputed once per time step
    lea     -4(%r12), %r10          # vector bound: iterate i while i < n-4
    lea     -1(%r12), %r11          # scalar bound: iterate i while i <= n-2

    # ---------------- B[i] = (A[i-1]+A[i]+A[i+1]) / 3.0 ----------------
    mov     $1, %rax                # rax = i
    cmp     %r10, %rax
    jge     .Lb_scalar
.Lb_vec:
    vmovupd -8(%r13,%rax,8), %ymm0  # A[i-1 .. i+2]
    vmovupd (%r13,%rax,8), %ymm1    # A[i   .. i+3]
    vmovupd 8(%r13,%rax,8), %ymm2   # A[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0     # divide by 3.0 exactly
    vmovupd %ymm0, (%r14,%rax,8)    # B[i .. i+3]
    add     $4, %rax
    cmp     %r10, %rax
    jl      .Lb_vec
.Lb_scalar:
    cmp     %r11, %rax              # while i <= n-2
    jge     .Lb_done
    vmovsd  -8(%r13,%rax,8), %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r13,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r14,%rax,8)
    inc     %rax
    jmp     .Lb_scalar
.Lb_done:

    # ---------------- A[i] = (B[i-1]+B[i]+B[i+1]) / 3.0 ----------------
    mov     $1, %rax                # rax = i
    cmp     %r10, %rax
    jge     .La_scalar
.La_vec:
    vmovupd -8(%r14,%rax,8), %ymm0  # B[i-1 .. i+2]
    vmovupd (%r14,%rax,8), %ymm1    # B[i   .. i+3]
    vmovupd 8(%r14,%rax,8), %ymm2   # B[i+1 .. i+4]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)    # A[i .. i+3]
    add     $4, %rax
    cmp     %r10, %rax
    jl      .La_vec
.La_scalar:
    cmp     %r11, %rax              # while i <= n-2
    jge     .Lstep_done
    vmovsd  -8(%r14,%rax,8), %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r14,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    inc     %rax
    jmp     .La_scalar
.Lstep_done:
    dec     %rbx
    jnz     .Ltime_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align  8
const3:
    .double 3.0

    .size   jacobi1d, .-jacobi1d
