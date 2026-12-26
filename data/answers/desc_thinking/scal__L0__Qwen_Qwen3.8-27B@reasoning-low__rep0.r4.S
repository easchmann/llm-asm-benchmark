.text
.globl scal
.type scal, @function
scal:
    # System V ABI: rdi = n, xmm0 = a, rsi = x
    mov     %rdi, %rcx          # rcx = n
    and     $-4, %rcx           # rcx = n & ~3
    shr     $2, %rcx            # rcx = number of 4-element groups

    # Broadcast a (xmm0) to ymm1 = [a, a, a, a]
    vmovddup  %xmm0, %xmm1              # xmm1 = [a, a]
    vinsertf128 %ymm1, %ymm1, %xmm1, $0  # ymm1[127:0] = xmm1
    vinsertf128 %ymm1, %ymm1, %xmm1, $1  # ymm1[255:128] = xmm1

.Lmain:
    test    %rcx, %rcx
    jz      .Ltail
    vmovupd   (%rsi), %ymm2         # load 4 doubles
    vmulpd    %ymm1, %ymm2, %ymm2   # multiply by a
    vmovupd   %ymm2, (%rsi)         # store 4 doubles back
    add     $32, %rsi
    dec     %rcx
    jmp     .Lmain

.Ltail:
    mov     %rdi, %r9
    and     $3, %r9                 # r9 = n % 4
    test    %r9, %r9
    jz      .Ldone
.Ltail_loop:
    vmovsd    (%rsi), %xmm2         # load one double
    vmulsd    %xmm0, %xmm2, %xmm2   # multiply by a
    vmovsd    %xmm2, (%rsi)         # store back
    add     $8, %rsi
    dec     %r9
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
