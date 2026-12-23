# jacobi1d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64
#
# Each outer iteration:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
# Elements 0 and n-1 of both arrays are never written.

    .text
    .globl jacobi1d
    .type  jacobi1d, @function
jacobi1d:
    push %rbx
    push %rbp
    push %r12
    push %r13

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov  %rsi, %rbx          # rbx = n
    mov  %rdx, %r12          # r12 = A
    mov  %rcx, %r13          # r13 = B

    # ymm3 = 4 copies of 1.0/3.0 (used by both phases every step)
    vmovupd .inv3(%rip), %ymm3

.Louter:
    # ---------------- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ----------------
    mov  %r12, %rax          # rax = &A[i-1]  (i-1 starts at 0)
    lea  8(%r12), %r10       # r10 = &A[i]
    lea  16(%r12), %r11      # r11 = &A[i+1]
    lea  8(%r13), %r8        # r8  = &B[i]
    lea  -2(%rbx), %rbp      # rbp = number of interior points = n-2

.Lvec1:
    cmp  $4, %rbp
    jl   .Ltail1
    vmovupd (%rax), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add  $32, %rax
    add  $32, %r10
    add  $32, %r11
    add  $32, %r8
    sub  $4, %rbp
    jmp  .Lvec1
.Ltail1:
    test %rbp, %rbp
    jz   .Lphase2
.Ls1:
    movsd (%rax), %xmm0
    addsd (%r10), %xmm0
    addsd (%r11), %xmm0
    mulsd .inv3(%rip), %xmm0
    movsd %xmm0, (%r8)
    add  $8, %rax
    add  $8, %r10
    add  $8, %r11
    add  $8, %r8
    dec  %rbp
    jnz  .Ls1

.Lphase2:
    # ---------------- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ----------------
    mov  %r13, %rax          # rax = &B[i-1]
    lea  8(%r13), %r10       # r10 = &B[i]
    lea  16(%r13), %r11      # r11 = &B[i+1]
    lea  8(%r12), %r8        # r8  = &A[i]
    lea  -2(%rbx), %rbp

.Lvec2:
    cmp  $4, %rbp
    jl   .Ltail2
    vmovupd (%rax), %ymm0
    vmovupd (%r10), %ymm1
    vmovupd (%r11), %ymm2
    vaddpd %ymm1, %ymm0, %ymm0
    vaddpd %ymm2, %ymm0, %ymm0
    vmulpd %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r8)
    add  $32, %rax
    add  $32, %r10
    add  $32, %r11
    add  $32, %r8
    sub  $4, %rbp
    jmp  .Lvec2
.Ltail2:
    test %rbp, %rbp
    jz   .Lnext
.Ls2:
    movsd (%rax), %xmm0
    addsd (%r10), %xmm0
    addsd (%r11), %xmm0
    mulsd .inv3(%rip), %xmm0
    movsd %xmm0, (%r8)
    add  $8, %rax
    add  $8, %r10
    add  $8, %r11
    add  $8, %r8
    dec  %rbp
    jnz  .Ls2

.Lnext:
    dec  %rdi                # one time step done
    jnz  .Louter

    vzeroupper
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 32
    # 1.0/3.0 rounded to double, replicated 4 times for the ymm multiply;
    # the scalar tail loop reuses the first 8 bytes of the same constant.
.inv3:
    .double 0.333333333333333333
    .double 0.333333333333333333
    .double 0.333333333333333333
    .double 0.333333333333333333
