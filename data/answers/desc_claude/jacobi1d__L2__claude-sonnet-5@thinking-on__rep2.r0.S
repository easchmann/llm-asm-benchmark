# jacobi1d.S
# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# SysV AMD64 calling convention:
#   rdi = tsteps
#   rsi = n
#   rdx = A
#   rcx = B
#
# Each timestep does two passes:
#   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for i in 1 .. n-2
#   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for i in 1 .. n-2
#
# Since within a single pass all reads come from one array and all
# writes go to the other array, the pass is fully data-parallel and
# can be vectorized with AVX (4 doubles per iteration), with a scalar
# tail for the remainder.

    .text
    .globl jacobi1d
    .type jacobi1d, @function

# Macro implementing one full pass: dst[i] = (src[i-1]+src[i]+src[i+1])/3
# for i = 1 .. count (count kept in %r10, constant across invocations).
# Uses %rax (index), %r9 (remaining count), %ymm1-%ymm3 / %xmm1 (scratch),
# %ymm0 must already hold the broadcasted constant 1/3.
    .macro STENCIL_PASS SRC, DST
    mov     $1, %rax
    mov     %r10, %r9
.Lvec_\@:
    cmp     $4, %r9
    jl      .Lscalar_\@
    vmovupd -8(\SRC,%rax,8), %ymm1
    vmovupd (\SRC,%rax,8), %ymm2
    vmovupd 8(\SRC,%rax,8), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (\DST,%rax,8)
    add     $4, %rax
    sub     $4, %r9
    jmp     .Lvec_\@
.Lscalar_\@:
    cmp     $0, %r9
    jz      .Ldone_pass_\@
    movsd   -8(\SRC,%rax,8), %xmm1
    addsd   (\SRC,%rax,8), %xmm1
    addsd   8(\SRC,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (\DST,%rax,8)
    inc     %rax
    dec     %r9
    jmp     .Lscalar_\@
.Ldone_pass_\@:
    .endm

jacobi1d:
    # r10 = count = n - 2  (number of interior points, >=1 since n>=3)
    mov     %rsi, %r10
    sub     $2, %r10

    # ymm0 = broadcast(1.0/3.0)
    vbroadcastsd third(%rip), %ymm0

    # r8 = tsteps counter
    mov     %rdi, %r8

.Ltstep_loop:
    test    %r8, %r8
    jz      .Ldone

    # B[i] = (A[i-1]+A[i]+A[i+1]) / 3
    STENCIL_PASS %rdx, %rcx
    # A[i] = (B[i-1]+B[i]+B[i+1]) / 3
    STENCIL_PASS %rcx, %rdx

    dec     %r8
    jnz     .Ltstep_loop

.Ldone:
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
third:
    .double 0.333333333333333333
