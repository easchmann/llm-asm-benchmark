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
    xor %r10, %r10            # r10 = row index offset (actual row i = r10+1)
.Lrow\@:
    cmp %rbx, %r10
    jge .Lrowdone\@

    mov %r10, %rax
    inc %rax                 # rax = i (actual row index)
    imul %r9, %rax            # rax = i * n * 8  (byte offset of row i)
    lea (\src, %rax), %rcx   # rcx = &src[i*n]      (row base)
    lea (\dst, %rax), %rdx   # rdx = &dst[i*n]      (row base)
    lea (%rcx, %r9), %rsi      # rsi = &src[(i+1)*n]  (row below)
    mov %rcx, %rdi
    sub %r9, %rdi             # rdi = &src[(i-1)*n]  (row above)

    xor %r11, %r11            # r11 = col index offset (actual col j = r11+1)
.Lcolvec\@:
    mov %rbx, %r8
    sub %r11, %r8
    cmp $4, %r8
    jl .Lcoltail\@

    lea (,%r11,8), %rax
    add $8, %rax               # rax = (j)*8 byte offset of column j within row

    vmovupd (%rcx,%rax), %ymm0        # center
    vmovupd -8(%rcx,%rax), %ymm1    # left
    vmovupd 8(%rcx,%rax), %ymm2    # right
    vmovupd (%rsi,%rax), %ymm3        # down
    vmovupd (%rdi,%rax), %ymm4        # up
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm5, %ymm0, %ymm0
    vmovupd %ymm0, (%rdx,%rax)

    add $4, %r11
    jmp .Lcolvec\@

.Lcoltail\@:
    cmp %rbx, %r11
    jge .Lcoldone\@

    lea (,%r11,8), %rax
    add $8, %rax

    vmovsd (%rcx,%rax), %xmm0
    vmovsd -8(%rcx,%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd 8(%rcx,%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rsi,%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd (%rdi,%rax), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmulsd %xmm5, %xmm0, %xmm0
    vmovsd %xmm0, (%rdx,%rax)

    inc %r11
    jmp .Lcoltail\@

.Lcoldone\@:
    inc %r10
    jmp .Lrow\@
.Lrowdone\@:
.endm

jacobi2d:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r12            # r12 = tsteps
    mov %rsi, %r13            # r13 = n
    mov %rdx, %r14            # r14 = A
    mov %rcx, %r15            # r15 = B

    mov %r13, %rbx
    sub $2, %rbx               # rbx = m = n-2  (number of interior rows/cols)

    mov %r13, %r9
    shl $3, %r9                # r9 = n*8  (row stride in bytes)

    # ymm5/xmm5 = broadcast 0.2
    mov $0x3FC999999999999A, %rax
    movq %rax, %xmm5
    vbroadcastsd %xmm5, %ymm5

    test %r12, %r12
    jle .Ldone_t
    test %rbx, %rbx
    jle .Ldone_t

.Lt_loop:
    STENCIL %r14, %r15        # B = f(A)
    STENCIL %r15, %r14        # A = f(B)

    dec %r12
    jnz .Lt_loop

.Ldone_t:
    vzeroupper

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size jacobi2d,.-jacobi2d
