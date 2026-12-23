# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention.
# Vectorized 4-wide with AVX (VEX-encoded); 2-wide and scalar tails; no AVX-512.

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov %rsi, %r14
    shl $3, %r14                 # r14 = jstep = 8*n
    mov %rsi, %r13
    imul %r14, %r13              # r13 = istep = 8*n*n
    mov %rsi, %rax
    imul %rsi, %rax              # n*n
    add %rsi, %rax
    inc %rax                     # n*n + n + 1
    shl $3, %rax                 # byte offset of element (1,1,1)
    add %rax, %rdx
    add %rax, %rcx               # A, B now point at (1,1,1)
    mov %rdx, %rbx               # rbx: source i-level base pointer
    mov %rcx, %r12               # r12: destination i-level base pointer
    mov %rsi, %r15
    sub $2, %r15                 # r15 = kcount = n - 2 (>= 1)

.Ltime:
    xchg %rbx, %r12              # exchange src/dst roles each timestep
    vmovapd .Ltwo(%rip), %ymm0   # {2.0 x4}; lower xmm half usable
    vmovapd .Lone8(%rip), %ymm1  # {0.125 x4}; lower xmm half usable

    mov %r15, %r8                # i counter = n - 2, i = 1..n-2
.Li:
    mov %rbx, %r10               # r10 = src j-level pointer (at (i,1,1))
    mov %r12, %rbp               # rbp = dst j-level pointer
    mov %r15, %r9                # j counter = n - 2, j = 1..n-2
.Lj:
    mov %r10, %r11               # r11 = src k pointer (at (i,j,1))
    mov %rbp, %rsi               # rsi = dst k pointer
    mov %r15, %rcx               # k counter = kcount

    cmp $4, %rcx
    jb .Lktail
.Lkv:                            # 4-wide AVX body: k, k+1, k+2, k+3
    vmovupd (%r11), %ymm2        # center c
    vmovupd 8(%r11), %ymm3       # k+1
    vmovupd -8(%r11), %ymm4      # k-1
    vmovupd (%r11,%r14), %ymm5   # j+1
    vmovupd (%r14,%r11), %ymm6   # j-1
    vmovupd (%r11,%r13), %ymm7   # i+1
    vmovupd (%r13,%r11), %ymm8   # i-1
    vaddpd %ymm2, %ymm2, %ymm9   # two_c = c + c (exact)
    vsubpd %ymm9, %ymm3, %ymm3   # (k+1) - 2c
    vaddpd %ymm4, %ymm3, %ymm3   #          + (k-1)
    vsubpd %ymm9, %ymm5, %ymm5   # (j+1) - 2c
    vaddpd %ymm6, %ymm5, %ymm5   #          + (j-1)
    vsubpd %ymm9, %ymm7, %ymm7   # (i+1) - 2c
    vaddpd %ymm8, %ymm7, %ymm7   #          + (i-1)
    vaddpd %ymm5, %ymm3, %ymm10  # kterm + jterm
    vaddpd %ymm7, %ymm10, %ymm10 # + iterm
    vmulpd %ymm1, %ymm10, %ymm10 # * 0.125 (exact)
    vaddpd %ymm2, %ymm10, %ymm10 # + center
    vmovupd %ymm10, (%rsi)
    add $32, %r11
    add $32, %rsi
    sub $4, %rcx
    cmp $4, %rcx
    jae .Lkv

.Lktail:                         # rcx = kcount mod 4 (0..3) remains
    test $2, %ecx
    jz .Lkscalar
.Lktwo:                          # exactly 2 elements left: 128-bit kernel
    vmovupd (%r11), %xmm2
    vmovupd 8(%r11), %xmm3
    vmovupd -8(%r11), %xmm4
    vmovupd (%r11,%r14), %xmm5
    vmovupd (%r14,%r11), %xmm6
    vmovupd (%r11,%r13), %xmm7
    vmovupd (%r13,%r11), %xmm8
    vaddpd %xmm2, %xmm2, %xmm9
    vsubpd %xmm9, %xmm3, %xmm3
    vaddpd %xmm4, %xmm3, %xmm3
    vsubpd %xmm9, %xmm5, %xmm5
    vaddpd %xmm6, %xmm5, %xmm5
    vsubpd %xmm9, %xmm7, %xmm7
    vaddpd %xmm8, %xmm7, %xmm7
    vaddpd %xmm5, %xmm3, %xmm10
    vaddpd %xmm7, %xmm10, %xmm10
    vmulpd %xmm1, %xmm10, %xmm10
    vaddpd %xmm2, %xmm10, %xmm10
    vmovupd %xmm10, (%rsi)
    add $16, %r11
    add $16, %rsi

.Lkscalar:
    test $1, %ecx
    jz .Lkdone
.Lkone:                          # exactly 1 element left: scalar kernel
    vmovsd (%r11), %xmm2
    vmovsd 8(%r11), %xmm3
    vmovsd -8(%r11), %xmm4
    vmovsd (%r11,%r14), %xmm5
    vmovsd (%r14,%r11), %xmm6
    vmovsd (%r11,%r13), %xmm7
    vmovsd (%r13,%r11), %xmm8
    vaddsd %xmm2, %xmm2, %xmm9
    vsubsd %xmm9, %xmm3, %xmm3
    vaddsd %xmm4, %xmm3, %xmm3
    vsubsd %xmm9, %xmm5, %xmm5
    vaddsd %xmm6, %xmm5, %xmm5
    vsubsd %xmm9, %xmm7, %xmm7
    vaddsd %xmm8, %xmm7, %xmm7
    vaddsd %xmm5, %xmm3, %xmm10
    vaddsd %xmm7, %xmm10, %xmm10
    vmulsd %xmm1, %xmm10, %xmm10
    vaddsd %xmm2, %xmm10, %xmm10
    vmovsd %xmm10, (%rsi)
    add $8, %r11
    add $8, %rsi

.Lkdone:
    add %r14, %r10               # advance src j-level pointer: next j
    add %r14, %rbp               # advance dst j-level pointer: next j
    dec %r9
    jnz .Lj

    add %r13, %rbx               # advance src i-level pointer: next i
    add %r13, %r12               # advance dst i-level pointer: next i
    dec %r8
    jnz .Li

    # restore rbx/r12 to their (1,1,1) positions
    mov %r15, %rax
    imul %r13, %rax              # (n-2) * istep
    sub %rax, %rbx
    sub %rax, %r12

    dec %rdi
    jnz .Ltime

    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

    .size heat3d, .-heat3d

    .section .rodata
    .align 32
.Ltwo:
    .double 2.0, 2.0, 2.0, 2.0
.Lone8:
    .double 0.125, 0.125, 0.125, 0.125
