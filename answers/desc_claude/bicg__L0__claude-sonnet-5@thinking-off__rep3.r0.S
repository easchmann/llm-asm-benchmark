.globl bicg
.type bicg,@function

bicg:
    # rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, [rsp+8] = r (stack arg)
    # Need r (6th arg) from stack
    mov     16(%rsp), %r11      # r (after return address at 8(%rsp))
    # Wait: calling convention args: rdi,rsi,rdx,rcx,r8,r9 are first 6 args.
    # m=rdi, n=rsi, A=rdx, s=rcx, q=r8, p=r9, r = 7th arg -> on stack at 8(%rsp)
    mov     8(%rsp), %r11       # r11 = r pointer

    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp

    mov     %rdi, %r12          # m
    mov     %rsi, %r13          # n
    mov     %rdx, %r14          # A
    mov     %rcx, %r15          # s
    mov     %r8,  %rbp          # q
    mov     %r9,  %rbx          # p
    # r11 = r

    # zero s[0..m-1]
    xor     %rax, %rax
    test    %r12, %r12
    jz      .Lskip_zero_s
.Lzero_s_loop:
    movsd   %xmm0, (%r15,%rax,8)
    inc     %rax
    cmp     %r12, %rax
    jl      .Lzero_s_loop
    pxor    %xmm0, %xmm0
.Lskip_zero_s:
    pxor    %xmm0, %xmm0

    xor     %rax, %rax          # i = 0 (outer loop index, n)
    test    %r13, %r13
    jz      .Ldone

.Louter:
    # q[i] = 0.0
    pxor    %xmm1, %xmm1
    movsd   %xmm1, (%rbp,%rax,8)

    # load r[i] into xmm2 (broadcast)
    vmovsd  (%r11,%rax,8), %xmm2, %xmm2
    vmovddup %xmm2, %xmm2        # xmm2 = r[i] in both lanes

    # row pointer: A + i*m*8
    mov     %rax, %r10
    imul    %r12, %r10
    lea     (%r14,%r10,8), %r9   # r9 = &A[i*m]

    xor     %rcx, %rcx           # j = 0
    vxorpd  %ymm3, %ymm3, %ymm3  # accumulator for q[i], 4 doubles

    mov     %r12, %r8
    and     $-4, %r8             # m rounded down to multiple of 4

    test    %r8, %r8
    jz      .Lscalar_tail_setup

.Lvec_loop:
    # load A row chunk
    vmovupd (%r9,%rcx,8), %ymm4        # A[i*m+j .. +3]
    # s[j] += r[i]*A[...]
    vmovupd (%r15,%rcx,8), %ymm5       # s[j..j+3]
    vmulpd  %ymm4, %ymm2, %ymm6        # r[i]*A
    vaddpd  %ymm5, %ymm6, %ymm5
    vmovupd %ymm5, (%r15,%rcx,8)
    # q[i] accumulate: A*p[j]
    vmovupd (%rbx,%rcx,8), %ymm7       # p[j..j+3]
    vmulpd  %ymm4, %ymm7, %ymm7
    vaddpd  %ymm3, %ymm7, %ymm3

    add     $4, %rcx
    cmp     %r8, %rcx
    jl      .Lvec_loop

    # horizontal sum of ymm3 into scalar
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    # xmm3 low = partial sum for q[i]

    jmp     .Lscalar_tail

.Lscalar_tail_setup:
    pxor    %xmm3, %xmm3

.Lscalar_tail:
    cmp     %r12, %rcx
    jge     .Lrow_done
.Lscalar_loop:
    movsd   (%r9,%rcx,8), %xmm4        # A[i*m+j]
    movsd   %xmm2, %xmm5
    mulsd   %xmm4, %xmm5               # r[i]*A
    movsd   (%r15,%rcx,8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r15,%rcx,8)

    movsd   (%rbx,%rcx,8), %xmm7       # p[j]
    mulsd   %xmm4, %xmm7
    addsd   %xmm7, %xmm3

    inc     %rcx
    cmp     %r12, %rcx
    jl      .Lscalar_loop

.Lrow_done:
    movsd   (%rbp,%rax,8), %xmm1
    addsd   %xmm3, %xmm1
    movsd   %xmm1, (%rbp,%rax,8)

    inc     %rax
    cmp     %r13, %rax
    jl      .Louter

.Ldone:
    vzeroupper
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
