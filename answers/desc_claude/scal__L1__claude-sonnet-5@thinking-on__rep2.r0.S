.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes

    xor %rax, %rax                 # rax = current index
    mov %rdi, %rcx
    sub $4, %rcx                   # rcx = n - 4 (signed)
    cmp $0, %rcx
    jl .Lscalar                    # if n < 4, skip vector loop

.Lvec_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    add $4, %rax
    cmp %rcx, %rax
    jle .Lvec_loop

.Lscalar:
    cmp %rdi, %rax
    jge .Ldone

.Lscalar_loop:
    vmovsd (%rsi,%rax,8), %xmm1
    vmulsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rsi,%rax,8)
    inc %rax
    cmp %rdi, %rax
    jl .Lscalar_loop

.Ldone:
    vzeroupper
    ret
