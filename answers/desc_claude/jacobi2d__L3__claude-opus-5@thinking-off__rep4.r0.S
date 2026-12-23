    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   for 1<=i,j<=n-2: B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1]
#                                           + A[i+1][j] + A[i-1][j])
#   for 1<=i,j<=n-2: A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1]
#                                           + B[i+1][j] + B[i-1][j])

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone

    # ninner = n - 2  (number of interior columns / rows)
    mov     %rsi, %r15
    sub     $2, %r15
    jle     .Ldone                  # n < 3 -> nothing to do (n>=3 guaranteed)

    # broadcast 0.2
    vbroadcastsd .Lc02(%rip), %ymm15

    mov     %rdi, %r14              # remaining tsteps
    mov     %rdx, %r12              # src = A
    mov     %rcx, %r13              # dst = B

.Ltstep:
    # ---- sweep 1: src -> dst ----
    mov     %r12, %rdi
    mov     %r13, %rcx
    call_sweep1:
    # inline sweep (no function calls allowed); use macro-style duplicated code
    # setup: row stride in bytes
    mov     %rsi, %rax
    shl     $3, %rax                # rowbytes = n*8
    mov     %rax, %r8               # r8 = rowbytes

    # pointers for i = 1
    #   pc = src + (1*n + 1)*8        center
    #   pu = pc - rowbytes            up
    #   pd = pc + rowbytes            down
    #   pl = pc - 8, pr = pc + 8
    #   pB = dst + (1*n + 1)*8
    mov     %r8, %r9
    add     $8, %r9                 # offset of (1,1) in bytes = rowbytes + 8
    lea     (%rdi,%r9), %r10        # r10 = &src[1][1]
    lea     (%rcx,%r9), %r11        # r11 = &dst[1][1]

    mov     %r15, %rbx              # rows remaining
.Lrow1:
    mov     %r15, %rdx              # cols remaining
    mov     %r10, %rax              # center ptr
    mov     %r11, %rcx              # out ptr

    cmp     $4, %rdx
    jb      .Lscalar1
.Lvec1:
    vmovupd (%rax), %ymm0           # center
    vmovupd -8(%rax), %ymm1         # left
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm2          # right
    vaddpd  %ymm2, %ymm0, %ymm0
    mov     %rax, %r9
    sub     %r8, %r9
    vmovupd (%r9), %ymm3            # up
    vaddpd  %ymm3, %ymm0, %ymm0
    mov     %rax, %r9
    add     %r8, %r9
    vmovupd (%r9), %ymm4            # down
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add     $32, %rax
    add     $32, %rcx
    sub     $4, %rdx
    cmp     $4, %rdx
    jae     .Lvec1

.Lscalar1:
    test    %rdx, %rdx
    jz      .Lrowend1
.Lsc1loop:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    mov     %rax, %r9
    sub     %r8, %r9
    vaddsd  (%r9), %xmm0, %xmm0
    mov     %rax, %r9
    add     %r8, %r9
    vaddsd  (%r9), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    add     $8, %rax
    add     $8, %rcx
    dec     %rdx
    jnz     .Lsc1loop

.Lrowend1:
    add     %r8, %r10
    add     %r8, %r11
    dec     %rbx
    jnz     .Lrow1

    # ---- sweep 2: dst -> src ----
    mov     %r13, %rdi              # src2 = B
    mov     %r12, %rcx              # dst2 = A

    mov     %rsi, %rax
    shl     $3, %rax
    mov     %rax, %r8

    mov     %r8, %r9
    add     $8, %r9
    lea     (%rdi,%r9), %r10
    lea     (%rcx,%r9), %r11

    mov     %r15, %rbx
.Lrow2:
    mov     %r15, %rdx
    mov     %r10, %rax
    mov     %r11, %rcx

    cmp     $4, %rdx
    jb      .Lscalar2
.Lvec2:
    vmovupd (%rax), %ymm0
    vmovupd -8(%rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%rax), %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    mov     %rax, %r9
    sub     %r8, %r9
    vmovupd (%r9), %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    mov     %rax, %r9
    add     %r8, %r9
    vmovupd (%r9), %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    add     $32, %rax
    add     $32, %rcx
    sub     $4, %rdx
    cmp     $4, %rdx
    jae     .Lvec2

.Lscalar2:
    test    %rdx, %rdx
    jz      .Lrowend2
.Lsc2loop:
    vmovsd  (%rax), %xmm0
    vaddsd  -8(%rax), %xmm0, %xmm0
    vaddsd  8(%rax), %xmm0, %xmm0
    mov     %rax, %r9
    sub     %r8, %r9
    vaddsd  (%r9), %xmm0, %xmm0
    mov     %rax, %r9
    add     %r8, %r9
    vaddsd  (%r9), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    add     $8, %rax
    add     $8, %rcx
    dec     %rdx
    jnz     .Lsc2loop

.Lrowend2:
    add     %r8, %r10
    add     %r8, %r11
    dec     %rbx
    jnz     .Lrow2

    dec     %r14
    jnz     .Ltstep

    vzeroupper
.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
