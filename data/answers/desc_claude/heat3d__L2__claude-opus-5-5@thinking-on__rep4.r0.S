    .text
    .globl  heat3d
    .type   heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

# SWEEP srcmem, dstmem : dst = src + 0.125*(Di+Dj+Dk) on the interior
.macro SWEEP srcmem, dstmem
    movq    \srcmem, %r11            # src center base
    movq    %r11, %r12
    subq    %r9, %r12                # src - plane  (i-1)
    leaq    (%r11,%r9), %r13         # src + plane  (i+1)
    movq    %r11, %r14
    subq    %r8, %r14                # src - row    (j-1)
    leaq    (%r11,%r8), %r15         # src + row    (j+1)
    movq    \dstmem, %rbx            # dst base
    leaq    8(%r9,%r8), %rdx         # byte offset of (1,1,1)
    movq    %rsi, %rax               # i count = m
.Li\@:
    movq    %rsi, %rcx               # j count = m
.Lj\@:
    movq    %rdx, %r10               # running byte offset
    movq    %rsi, %rbp               # k count = m
.Lv\@:
    cmpq    $4, %rbp
    jb      .Lt\@
    vmovupd (%r11,%r10), %ymm0       # c
    vmovupd -8(%r11,%r10), %ymm1     # k-1
    vmovupd 8(%r11,%r10), %ymm2      # k+1
    vmulpd  %ymm14, %ymm0, %ymm3     # 2c
    vmovupd (%r13,%r10), %ymm4       # i+1
    vsubpd  %ymm3, %ymm4, %ymm4
    vaddpd  (%r12,%r10), %ymm4, %ymm4
    vmovupd (%r15,%r10), %ymm5       # j+1
    vsubpd  %ymm3, %ymm5, %ymm5
    vaddpd  (%r14,%r10), %ymm5, %ymm5
    vsubpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm4
    vmovupd %ymm4, (%rbx,%r10)
    addq    $32, %r10
    subq    $4, %rbp
    jmp     .Lv\@
.Lt\@:
    testq   %rbp, %rbp
    jz      .Lte\@
.Ls\@:
    vmovsd  (%r11,%r10), %xmm0
    vmovsd  -8(%r11,%r10), %xmm1
    vmovsd  8(%r11,%r10), %xmm2
    vmulsd  %xmm14, %xmm0, %xmm3
    vmovsd  (%r13,%r10), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vaddsd  (%r12,%r10), %xmm4, %xmm4
    vmovsd  (%r15,%r10), %xmm5
    vsubsd  %xmm3, %xmm5, %xmm5
    vaddsd  (%r14,%r10), %xmm5, %xmm5
    vsubsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm4
    vmovsd  %xmm4, (%rbx,%r10)
    addq    $8, %r10
    decq    %rbp
    jnz     .Ls\@
.Lte\@:
    addq    %r8, %rdx                # next row
    decq    %rcx
    jnz     .Lj\@
    leaq    (%rdx,%r8,2), %rdx       # skip 2 boundary rows -> next plane
    decq    %rax
    jnz     .Li\@
.endm

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp
    movq    %rdx, 0(%rsp)            # A
    movq    %rcx, 8(%rsp)            # B

    leaq    0(,%rsi,8), %r8          # row stride bytes = n*8
    movq    %r8, %r9
    imulq   %rsi, %r9                # plane stride bytes = n*n*8
    subq    $2, %rsi                 # m = n-2

    movabsq $0x3FC0000000000000, %rax   # 0.125
    vmovq   %rax, %xmm15
    vbroadcastsd %xmm15, %ymm15
    movabsq $0x4000000000000000, %rax   # 2.0
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

    testq   %rdi, %rdi
    jle     .Ldone
.Lt:
    SWEEP   0(%rsp), 8(%rsp)         # B = step(A)
    SWEEP   8(%rsp), 0(%rsp)         # A = step(B)
    decq    %rdi
    jnz     .Lt

.Ldone:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
