.text
.globl scal
.type scal,@function

scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes (xmm0 still = a)

    xor     %rcx, %rcx             # index = 0
    mov     %rdi, %rax
    and     $-4, %rax               # rax = largest multiple of 4 <= n

.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lrem_loop
    vmovupd (%rsi,%rcx,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .Lvec_loop

.Lrem_loop:
    cmp     %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret

.size scal,.-scal
