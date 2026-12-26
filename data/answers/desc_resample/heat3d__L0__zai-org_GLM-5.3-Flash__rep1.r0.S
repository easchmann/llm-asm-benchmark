# heat3d - 3D heat equation stencil (Jacobi), 2 timesteps per iteration
# void heat3d(long tsteps, long n, double *A, double *B)
# AVX implementation; element (i,j,k) at ((i*n)+j)*n + k.
# Math: B = 0.125*(Aip - 2*A + Aim) + 0.125*(Ajp - 2*A + Ajm)
#         + 0.125*(Akp - 2*A + Akm) + A
# Opmization: for each (i,j) the 6 neighbor terms and center are
# accumulated with the same rounding order as the C reference, then
# multiplied once by 0.125 (exact, power of two) and center is added.

    .text
    .globl  heat3d
    .type   heat3d, @function

# Register plan:
#   rdx = current src array base (A first pass, then alternating)
#   [rsp+16] = current dst array base
#   r8  = n*n*8      (nn8)
#   r9  = n*8        (n8)
#   r10 = 2*tsteps   (passes remaining)
#   r11 = n-2        (max interior index / count)
#   r12 = i counter, r13 = j counter
#   r14 = byte offset within current row (k index * 8)
#   r15 = vector byte bound / scalar tail count
#   Per row pointers (all point at k=1 element of the row):
#   rax = center row, rbx = row j-1, rbp = row j+1,
#   rsi = row i-1,  rdi = row i+1,  rcx = dst row
#   ymm11/xmm11 = broadcast 0.125
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $48, %rsp

    # ---- constants derived from n ----
    mov     %rsi, %r9
    shl     $3, %r9                 # r9 = n*8
    mov     %rsi, %rax
    imul    %rsi, %rax
    shl     $3, %rax                # rax = n*n*8
    mov     %rax, %r8               # r8 = nn8
    mov     %rsi, %r11
    sub     $2, %r11                # r11 = n-2

    mov     %r11, %rax
    shr     $2, %rax                # full 4-lane chunks
    shl     $5, %rax                # *32 bytes
    mov     %rax, (%rsp)            # [rsp+0] = vector part byte count
    mov     %r11, %rax
    and     $3, %rax
    mov     %rax, 8(%rsp)           # [rsp+8] = scalar tail count

    mov     %rcx, 16(%rsp)          # B is initial dst; A stays in rdx
    mov     %rdi, %r10
    add     %r10, %r10              # r10 = 2*tsteps passes

    vmovapd .LC0(%rip), %ymm11      # 0.125 broadcast (all lanes)

.Lpass:
    mov     $1, %r12
.Li:
    # rows for (i, j=1)
    mov     %r12, %rax
    imul    %r8, %rax               # i*nn8
    lea     (%rax,%r9), %rbx
    add     $8, %rbx                # byte offset of (i,j=1,k=1)
    lea     (%rdx,%rbx), %rax       # center row ptr (k=1 element)
    mov     16(%rsp), %rcx
    add     %rbx, %rcx              # dst row ptr
    mov     %rax, %rbx
    sub     %r9, %rbx               # row j-1
    lea     (%rax,%r9), %rbp        # row j+1
    mov     %rax, %rsi
    sub     %r8, %rsi               # row i-1
    lea     (%rax,%r8), %rdi        # row i+1

    mov     %r11, %r13              # j = 1..n-2
.Lj:
    # ---- vector part: chunks of 4 k values ----
    xor     %r14, %r14
    mov     (%rsp), %r15
    test    %r15, %r15
    jz      .Lksc
.Lkvec:
    vmovupd (%rax,%r14), %ymm0        # center A(i,j,k..k+3)
    vmovupd 8(%rax,%r14), %ymm1       # A(i,j,k+1..k+4)
    vmovupd (%rbx,%r14), %ymm2        # A(i,j-1,k..k+3)
    vmovupd (%rbp,%r14), %ymm3        # A(i,j+1,k..k+3)
    vmovupd (%rsi,%r14), %ymm4        # A(i-1,j,k..k+3)
    vmovupd (%rdi,%r14), %ymm5        # A(i+1,j,k..k+3)
    vmovupd -8(%rax,%r14), %ymm6      # A(i,j,k-1..k+2)
    vaddpd  %ymm0, %ymm0, %ymm7       # 2*center
    vsubpd  %ymm7, %ymm5, %ymm8       # A(ip) - 2c
    vaddpd  %ymm4, %ymm8, %ymm8       # term_i
    vsubpd  %ymm7, %ymm3, %ymm9       # A(jp) - 2c
    vaddpd  %ymm2, %ymm9, %ymm9       # term_j
    vsubpd  %ymm7, %ymm1, %ymm10      # A(kp) - 2c
    vaddpd  %ymm6, %ymm10, %ymm10     # term_k
    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm10, %ymm8, %ymm8
    vmulpd  %ymm11, %ymm8, %ymm8      # *0.125
    vaddpd  %ymm0, %ymm8, %ymm8       # + center
    vmovupd %ymm8, (%rcx,%r14)
    add     $32, %r14
    cmp     %r15, %r14
    jb      .Lkvec

.Lksc:
    # ---- scalar tail (up to 3 elements) ----
    mov     8(%rsp), %r15
    test    %r15, %r15
    jz      .Lkdone
.Lkscloop:
    vmovsd  (%rax,%r14), %xmm0
    vmovsd  8(%rax,%r14), %xmm1
    vmovsd  (%rbx,%r14), %xmm2
    vmovsd  (%rbp,%r14), %xmm3
    vmovsd  (%rsi,%r14), %xmm4
    vmovsd  (%rdi,%r14), %xmm5
    vmovsd  -8(%rax,%r14), %xmm6
    vaddsd  %xmm0, %xmm0, %xmm7
    vsubsd  %xmm7, %xmm5, %xmm8
    vaddsd  %xmm4, %xmm8, %xmm8
    vsubsd  %xmm7, %xmm3, %xmm9
    vaddsd  %xmm2, %xmm9, %xmm9
    vsubsd  %xmm7, %xmm1, %xmm10
    vaddsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm11, %xmm8, %xmm8
    vaddsd  %xmm0, %xmm8, %xmm8
    vmovsd  %xmm8, (%rcx,%r14)
    add     $8, %r14
    dec     %r15
    jnz     .Lkscloop
.Lkdone:
    # shift all rows by one j (only pointers move)
    mov     %rax, %rbx              # jm <- old center
    mov     %rbp, %rax              # center <- old jp
    add     %r9, %rbp               # jp += n*8
    add     %r9, %rsi               # im += n*8
    add     %r9, %rdi               # ip += n*8
    add     %r9, %rcx               # dst row += n*8
    dec     %r13
    jnz     .Lj
    inc     %r12
    cmp     %r11, %r12
    jle     .Li

    # swap src/dst for the second half-sweep of this timestep
    mov     16(%rsp), %rax
    mov     %rdx, 16(%rsp)
    mov     %rax, %rdx
    dec     %r10
    jnz     .Lpass

    vzeroupper
    add     $48, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 32
.LC0:
    .double 0.125, 0.125, 0.125, 0.125

    .size heat3d, . - heat3d
