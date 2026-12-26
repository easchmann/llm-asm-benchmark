# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV x86-64: rdi=tsteps, rsi=n, rdx=A, rcx=B

.text
.globl jacobi2d
.type jacobi2d,@function

# Macro: one full stencil pass computing dst[] from src[] over all
# interior rows/cols. Uses persistent regs:
#   rbx = m (n-2), number of interior rows/cols
#   r9  = row stride in bytes (n*8)
# and ymm5/xmm5 = broadcast(0.2)
# Scratch regs used internally: rax, rcx, rdx, rsi, rdi, r8, r10, r11
.macro STENCIL src, dst
    xor r10, r10            # r10 = row index offset (actual row i = r10+1)
.Lrow\@:
    cmp r10, rbx
    jge .Lrowdone\@

    mov rax, r10
    inc rax                 # rax = i (actual row index)
    imul rax, r9            # rax = i * n * 8  (byte offset of row i)
    lea rcx, [\src + rax]   # rcx = &src[i*n]      (row base)
    lea rdx, [\dst + rax]   # rdx = &dst[i*n]      (row base)
    lea rsi, [rcx + r9]     # rsi = &src[(i+1)*n]  (row below)
    lea rdi, [rcx - r9]     # rdi = &src[(i-1)*n]  (row above)

    xor r11, r11            # r11 = col index offset (actual col j = r11+1)
.Lcolvec\@:
    mov r8, rbx
    sub r8, r11
    cmp r8, 4
    jl .Lcoltail\@

    lea rax, [r11*8]
    add rax, 8               # rax = (j)*8 byte offset of column j within row

    vmovupd ymm0, [rcx + rax]        # center
    vmovupd ymm1, [rcx + rax - 8]    # left
    vmovupd ymm2, [rcx + rax + 8]    # right
    vmovupd ymm3, [rsi + rax]        # down
    vmovupd ymm4, [rdi + rax]        # up
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5
    vmovupd [rdx + rax], ymm0

    add r11, 4
    jmp .Lcolvec\@

.Lcoltail\@:
    cmp r11, rbx
    jge .Lcoldone\@

    lea rax, [r11*8]
    add rax, 8

    vmovsd xmm0, [rcx + rax]
    vmovsd xmm1, [rcx + rax - 8]
    vaddsd xmm0, xmm0, xmm1
    vmovsd xmm1, [rcx + rax + 8]
    vaddsd xmm0, xmm0, xmm1
    vmovsd xmm1, [rsi + rax]
    vaddsd xmm0, xmm0, xmm1
    vmovsd xmm1, [rdi + rax]
    vaddsd xmm0, xmm0, xmm1
    vmulsd xmm0, xmm0, xmm5
    vmovsd [rdx + rax], xmm0

    inc r11
    jmp .Lcoltail\@

.Lcoldone\@:
    inc r10
    jmp .Lrow\@
.Lrowdone\@:
.endm

jacobi2d:
    push rbx
    push r12
    push r13
    push r14
    push r15

    mov r12, rdi            # r12 = tsteps
    mov r13, rsi            # r13 = n
    mov r14, rdx            # r14 = A
    mov r15, rcx            # r15 = B

    mov rbx, r13
    sub rbx, 2               # rbx = m = n-2  (number of interior rows/cols)

    mov r9, r13
    shl r9, 3                # r9 = n*8  (row stride in bytes)

    # ymm5/xmm5 = broadcast 0.2
    mov rax, 0x3FC999999999999A
    movq xmm5, rax
    vbroadcastsd ymm5, xmm5

    test r12, r12
    jle .Ldone_t
    test rbx, rbx
    jle .Ldone_t

.Lt_loop:
    STENCIL r14, r15        # B = f(A)
    STENCIL r15, r14        # A = f(B)

    dec r12
    jnz .Lt_loop

.Ldone_t:
    vzeroupper

    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    ret

.size jacobi2d,.-jacobi2d
