# scal: void scal(long n, double a, double *x)
# x[i] *= a for i in 0..n-1

.globl scal
.type scal, @function

scal:
    # System V AMD64: rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone          # n <= 0, nothing to do (but actually guaranteed >=1)

    # Broadcast scalar a into all lanes of ymm0 (or xmm0 for scalar)
    vbroadcastsd %xmm0, %ymm0   # ymm0 = [a a a a] (all 4 doubles)

    # Process elements in blocks of 4 (since we use AVX: 256-bit = 4 doubles)
    movq    %rdi, %rax
    andq    $-4, %rax           # rax = n & ~3 = largest multiple of 4 <= n
    je      .Ltail              # if no full blocks, skip to tail

    leaq    (%rsi,%rax,8), %rcx # rcx = &x[rax]  (pointer just past the block)

.Lblock:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    cmpq    %rcx, %rsi
    jb      .Lblock

.Ltail:
    # Handle remaining 0-3 elements with scalar code
    movq    %rdi, %rax
    andq    $3, %rax            # remainder count
    je      .Ldone

.Ltail_loop:
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1        # xmm1 = x[i] * a
    movsd   %xmm1, (%rsi)
    addq    $8, %rsi
    decq    %rax
    jne     .Ltail_loop

.Ldone:
    vzeroupper                  # clear upper AVX state for ABI compliance
    ret

.size scal, .-scal
