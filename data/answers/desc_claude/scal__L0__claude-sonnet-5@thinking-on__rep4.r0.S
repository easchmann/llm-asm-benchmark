# void scal(long n, double a, double *x)
# n -> rdi, a -> xmm0, x -> rsi
# SysV x86-64 ABI

.globl scal
.text
.type scal,@function
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1      # broadcast a into all 4 lanes of ymm1
                                    # (xmm0 itself is left unchanged)

    movq    %rdi, %rax
    shrq    $2, %rax               # number of 4-element blocks
    xorq    %rcx, %rcx             # current index

.Lvec_loop:
    testq   %rax, %rax
    jz      .Lvec_done
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    decq    %rax
    jmp     .Lvec_loop

.Lvec_done:
    vzeroupper

.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    ret

.size scal, .-scal
