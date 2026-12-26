#include <x86intrin.h>

.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # rdi = tsteps (long)
    # rsi = n (long)
    # rdx = A (double*)
    # rcx = B (double*)

    test %rdi, %rdi
    jle .Lreturn

    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r14        # tsteps
    mov %rsi, %r13        # n
    mov %rdx, %r12        # A
    mov %rcx, %r15        # B

    # Precompute loop count for vectorized body: (n-2)/4
    lea -2(%r13), %rax
    shr $2, %rax          # (n-2) >> 2
    test %rax, %rax
    jz .Lscalar_loop_entry

    vbroadcastsd .LC0(%rip), %ymm0   # 0.3333333333333333

.Ltsteps_loop:
    # ---------- Update B from A ----------
    xor %rbx, %rbx
.Lvec_B_loop:
    # Load 4 elements from A[i], A[i+1], A[i+2]
    vmovupd (%r12,%rbx,8), %ymm1          # A[i..i+3]
    vmovupd 8(%r12,%rbx,8), %ymm2         # A[i+1..i+4]
    vmovupd 16(%r12,%rbx,8), %ymm3        # A[i+2..i+5]

    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r15,%rbx,8)          # store to B[i..i+3]

    add $4, %rbx
    cmp %rax, %rbx
    jne .Lvec_B_loop

    # ---------- Update A from B ----------
    xor %rbx, %rbx
.Lvec_A_loop:
    vmovupd (%r15,%rbx,8), %ymm1
    vmovupd 8(%r15,%rbx,8), %ymm2
    vmovupd 16(%r15,%rbx,8), %ymm3

    vaddpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm4
    vmulpd %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rbx,8)

    add $4, %rbx
    cmp %rax, %rbx
    jne .Lvec_A_loop

    dec %r14
    jnz .Ltsteps_loop

    jmp .Lcleanup

.Lscalar_loop_entry:
    # n is small (< 6), use scalar for all steps
    mov %r14, %r14
.Lscalar_tsteps:
    mov $1, %rbx
    lea -1(%r13), %r10
.Lscalar_B:
    vmovsd (%r12,%rbx,8), %xmm1
    vmovsd 8(%r12,%rbx,8), %xmm2
    vmovsd -8(%r12,%rbx,8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r15,%rbx,8)
    inc %rbx
    cmp %r10, %rbx
    jne .Lscalar_B

    mov $1, %rbx
.Lscalar_A:
    vmovsd (%r15,%rbx,8), %xmm1
    vmovsd 8(%r15,%rbx,8), %xmm2
    vmovsd -8(%r15,%rbx,8), %xmm3
    vaddsd %xmm2, %xmm1, %xmm4
    vaddsd %xmm3, %xmm4, %xmm4
    vmulsd %xmm0, %xmm4, %xmm4
    vmovsd %xmm4, (%r12,%rbx,8)
    inc %rbx
    cmp %r10, %rbx
    jne .Lscalar_A

    dec %r14
    jnz .Lscalar_tsteps
    jmp .Lcleanup

.Lcleanup:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
.Lreturn:
    ret

.section .rodata
.align 32
.LC0:
    .long 0x55555555, 0x3fd55555    # 0.3333333333333333 as double
.size jacobi1d, .-jacobi1d
