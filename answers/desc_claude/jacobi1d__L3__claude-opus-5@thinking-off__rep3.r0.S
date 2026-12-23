    .text
    .globl jacobi1d
    .type   jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
//   rdi = tsteps, rsi = n, rdx = A, rcx = B
//
// Repeat tsteps times:
//   for i in 1..n-2:  B[i] = (A[i-1] + A[i] + A[i+1]) / 3
//   for i in 1..n-2:  A[i] = (B[i-1] + B[i] + B[i+1]) / 3

jacobi1d:
    .cfi_startproc
    push    %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset 3, -16
    push    %r12
    .cfi_def_cfa_offset 24
    .cfi_offset 12, -24
    push    %r13
    .cfi_def_cfa_offset 32
    .cfi_offset 13, -32
    push    %r14
    .cfi_def_cfa_offset 40
    .cfi_offset 14, -40
    push    %r15
    .cfi_def_cfa_offset 48
    .cfi_offset 15, -48

    test    %rdi, %rdi              // tsteps <= 0 -> nothing to do
    jle     .Ldone
    cmp     $3, %rsi                // n < 3 -> no interior elements
    jl      .Ldone

    mov     %rdi, %r12              // r12 = tsteps
    mov     %rdx, %r14              // r14 = A
    mov     %rcx, %r15              // r15 = B
    lea     -2(%rsi), %rbx          // rbx = cnt = n - 2  (interior count, >= 1)

    mov     %rbx, %r13
    and     $-4, %r13               // r13 = cnt & ~3  (vector trip bound)

    vbroadcastsd .LC_third(%rip), %ymm3     // ymm3 = { 1/3, 1/3, 1/3, 1/3 }

.Ltime_loop:

// ---------- Phase 1:  B[1..n-2] = (A[i-1]+A[i]+A[i+1]) * (1/3) ----------
    mov     %r14, %rdi              // src = A
    mov     %r15, %rsi              // dst = B
    xor     %rax, %rax              // i = 0
    test    %r13, %r13
    jz      .Lp1_tail

    .p2align 4
.Lp1_vec:
    lea     (%rdi,%rax,8), %r9      // &src[i]
    lea     (%rsi,%rax,8), %r10     // &dst[i]
    vmovupd (%r9), %ymm0            // src[i+0 .. i+3]
    vmovupd 8(%r9), %ymm1           // src[i+1 .. i+4]
    vmovupd 16(%r9), %ymm2          // src[i+2 .. i+5]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10)          // dst[i+1 .. i+4]
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lp1_vec

.Lp1_tail:
    cmp     %rbx, %rax
    jae     .Lp1_end
    .p2align 4
.Lp1_scalar:
    lea     (%rdi,%rax,8), %r9
    lea     (%rsi,%rax,8), %r10
    vmovsd  (%r9), %xmm0
    vaddsd  8(%r9), %xmm0, %xmm0
    vaddsd  16(%r9), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10)
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp1_scalar
.Lp1_end:

// ---------- Phase 2:  A[1..n-2] = (B[i-1]+B[i]+B[i+1]) * (1/3) ----------
    mov     %r15, %rdi              // src = B
    mov     %r14, %rsi              // dst = A
    xor     %rax, %rax              // i = 0
    test    %r13, %r13
    jz      .Lp2_tail

    .p2align 4
.Lp2_vec:
    lea     (%rdi,%rax,8), %r9
    lea     (%rsi,%rax,8), %r10
    vmovupd (%r9), %ymm0
    vmovupd 8(%r9), %ymm1
    vmovupd 16(%r9), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%r10)
    add     $4, %rax
    cmp     %r13, %rax
    jb      .Lp2_vec

.Lp2_tail:
    cmp     %rbx, %rax
    jae     .Lp2_end
    .p2align 4
.Lp2_scalar:
    lea     (%rdi,%rax,8), %r9
    lea     (%rsi,%rax,8), %r10
    vmovsd  (%r9), %xmm0
    vaddsd  8(%r9), %xmm0, %xmm0
    vaddsd  16(%r9), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%r10)
    add     $1, %rax
    cmp     %rbx, %rax
    jb      .Lp2_scalar
.Lp2_end:

    sub     $1, %r12
    jnz     .Ltime_loop

    vzeroupper

.Ldone:
    pop     %r15
    .cfi_def_cfa_offset 40
    pop     %r14
    .cfi_def_cfa_offset 32
    pop     %r13
    .cfi_def_cfa_offset 24
    pop     %r12
    .cfi_def_cfa_offset 16
    pop     %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc
    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.LC_third:
    .quad   0x3FD5555555555555      // nearest double to 1.0/3.0

    .section .note.GNU-stack,"",@progbits
