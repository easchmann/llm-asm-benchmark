# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
#
# System V AMD64, GNU assembler, AT&T syntax.
# Uses AVX/AVX2 (no AVX-512), no function calls.

.text
.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    # rax = n & ~3 (end index of the 4-wide vector part)
    # rcx = element index i
    # ymm0 = a broadcast to all four lanes (low lane still == a)
    # ymm1 = scratch

    vbroadcastsd    %xmm0, %ymm0        # AVX2: replicate a into ymm0[255:0]

    movq            %rdi, %rax          # rax = n
    andq            $-4, %rax           # rax = n - (n % 4)

    xorl            %ecx, %ecx          # i = 0

    # ---- vector part: 4 doubles per iteration ----
.Lvector:
    cmpq            %rax, %rcx
    jae             .Lscalar
    vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rcx,8)
    addq            $4, %rcx
    jmp             .Lvector

    # ---- scalar part: remaining 1..3 doubles ----
.Lscalar:
    cmpq            %rdi, %rcx          # while (i < n)
    jae             .Ldone
    vmovsd          (%rsi,%rcx,8), %xmm1
    vmulsd          %xmm0, %xmm1, %xmm1 # xmm0 low lane == a
    vmovsd          %xmm1, (%rsi,%rcx,8)
    incq            %rcx
    jmp             .Lscalar

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
