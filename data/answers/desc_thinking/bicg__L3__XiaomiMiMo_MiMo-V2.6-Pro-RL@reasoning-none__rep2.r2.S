    .text
    .globl  bicg
    .type   bicg, @function

bicg:
    # System V ABI:
    #   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %rbx          # rbx = A
    movq    %rcx, %r11          # r11 = s
    movq    %r8,  %r10          # r10 = q
    movq    %r9,  %rsi          # rsi = p
    movq    8(%rsp), %rax       # rax = r  (5 pushes->arg is at rsp+40; corrected below)
    # After 5 pushes, the arg at original 8(%rsp) is now at 40(%rsp)
    movq    40(%rsp), %rax      # rax = r
    movq    %rax, %r15          # r15 = r

    # ---------- zero s[0 .. m-1] ----------
    vpxor   %ymm0, %ymm0, %ymm0
    movq    %r11, %rdi
    movq    %r12, %rcx
.Lzs_vec:
    cmpq    $4, %rcx
    jb      .Lzs_tail
    vmovups %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rcx
    jmp     .Lzs_vec
.Lzs_tail:
    testq   %rcx, %rcx
    jz      .Lzs_done
.Lzs_tail_loop:
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lzs_tail_loop
.Lzs_done:

    # ---------- row loop: i = 0 .. n-1 ----------
    xorq    %r9, %r9
.Lrow:
    movq    %r9, %rax
    imulq   %r12, %rax
    leaq    (%rbx,%rax,8), %rdi     # rdi = &A[i][0]

    vbroadcastsd (%r15,%r9,8), %ymm5   # ymm5 = r[i]

    vpxor   %ymm1, %ymm1, %ymm1       # q accum scratch
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm7, %ymm7, %ymm7       # scalar tail q accumulator

    xorq    %rcx, %rcx                 # j = 0

    # 8-wide block while j+8 <= m
    leaq    -8(%r12), %rdx
.Lvec8:
    cmpq    %rdx, %rcx
    jg      .Lpre_vec4
    vmovups (%rdi,%rcx,8), %ymm3       # a0
    vmovups 32(%rdi,%rcx,8), %ymm4     # a1
    vmulpd  (%rsi,%rcx,8), %ymm3, %ymm0
    vmulpd  32(%rsi,%rcx,8), %ymm4, %ymm6
    vaddpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vmulpd  %ymm5, %ymm3, %ymm3
    vmulpd  %ymm5, %ymm4, %ymm4
    vmovups (%r11,%rcx,8), %ymm0
    vmovups 32(%r11,%rcx,8), %ymm6
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovups %ymm0, (%r11,%rcx,8)
    vmovups %ymm6, 32(%r11,%rcx,8)
    addq    $8, %rcx
    jmp     .Lvec8

.Lpre_vec4:
    leaq    -4(%r12), %rdx
.Lvec4:
    cmpq    %rdx, %rcx
    jg      .Lscal
    vmovups (%rdi,%rcx,8), %ymm3
    vmulpd  (%rsi,%rcx,8), %ymm3, %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm3, %ymm3
    vmovups (%r11,%rcx,8), %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vmovups %ymm0, (%r11,%rcx,8)
    addq    $4, %rcx
    jmp     .Lvec4

.Lscal:
    cmpq    %r12, %rcx
    jge     .Lreduce
    vmovsd  (%rdi,%rcx,8), %xmm3
    vmovsd  (%rsi,%rcx,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm7, %xmm4, %xmm7
    vmulsd  %xmm5, %xmm3, %xmm3
    vmovsd  (%r11,%rcx,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rcx,8)
    incq    %rcx
    jmp     .Lscal

.Lreduce:
    vextractf128 $1, %ymm1, %xmm3
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm3, %xmm1, %xmm1
    vaddpd  %xmm4, %xmm2, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
    vaddsd  %xmm7, %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%r9,8)        # q[i]

    incq    %r9
    cmpq    %r13, %r9
    jl      .Lrow

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   bicg, .-bicg
