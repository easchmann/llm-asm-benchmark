# void scal(long n, double a, double *x)
# x[i] = a * x[i] for i in [0, n)
.text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    # rcx = index i, rax = end of vector part (n & -4)
    vbroadcastsd    %xmm0, %ymm0        # ymm0 = [a, a, a, a]

    movq            %rdi, %rax
    andq            $-4, %rax           # rax = n - (n mod 4)

    # ---- vector part: 4 doubles per iteration ----
    xorl            %ecx, %ecx          # i = 0
    cmpq            %rax, %rcx
    jae             2f
1:  vmovupd         (%rsi,%rcx,8), %ymm1
    vmulpd          %ymm0, %ymm1, %ymm1
    vmovupd         %ymm1, (%rsi,%rcx,8)
    addq            $4, %rcx
    cmpq            %rax, %rcx
    jb              1b

    # ---- scalar part: remaining 0-3 elements ----
2:  cmpq            %rdi, %rcx
    jae             3f
    vmulsd          (%rsi,%rcx,8), %xmm0, %xmm1
    vmovsd          %xmm1, (%rsi,%rcx,8)
    incq            %rcx
    cmpq            %rdi, %rcx
    jb              2b

3:  vzeroupper
    ret
.size scal, .-scal
