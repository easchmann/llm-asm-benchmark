    .text
    .globl bicg
    .type bicg, @function

# void bicg(long m, long n, const double *A, double *s,
#           double *q, const double *p, const double *r)
#   rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r

bicg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     16(%rbp), %r10          # r10 = r pointer

    # --- zero s[0..m-1] ---
    vxorpd  %xmm0, %xmm0, %xmm0
    xor     %rax, %rax
    mov     %rdi, %r11
    and     $-4, %r11               # r11 = m & ~3
.Lzero4:
    cmp     %r11, %rax
    jge     .Lzero1_chk
    vmovupd %ymm0, (%rcx,%rax,8)
    add     $4, %rax
    jmp     .Lzero4
.Lzero1_chk:
.Lzero1:
    cmp     %rdi, %rax
    jge     .Lzero_done
    vmovsd  %xmm0, (%rcx,%rax,8)
    inc     %rax
    jmp     .Lzero1
.Lzero_done:

    # --- main loop over rows ---
    xor     %r12, %r12              # r12 = i
    mov     %rdx, %r13              # r13 = row pointer = A + i*m
    mov     %rdi, %r14
    and     $-4, %r14               # r14 = m & ~3  (vector trip count)

.Lrow_loop:
    cmp     %rsi, %r12
    jge     .Ldone

    vbroadcastsd (%r10,%r12,8), %ymm3   # ymm3 = r[i] broadcast
    vxorpd  %ymm2, %ymm2, %ymm2         # accumulator for q[i]

    xor     %rax, %rax                  # j = 0

.Lvec_loop:
    cmp     %r14, %rax
    jge     .Lvec_tail

    vmovupd (%r13,%rax,8), %ymm0        # A[i][j..j+3]
    vmulpd  (%r9,%rax,8), %ymm0, %ymm1  # * p[j..]
    vaddpd  %ymm1, %ymm2, %ymm2         # accumulate q
    vmulpd  %ymm3, %ymm0, %ymm1         # r[i]*A
    vaddpd  (%rcx,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%rax,8)

    add     $4, %rax
    jmp     .Lvec_loop

.Lvec_tail:
    # horizontal sum of ymm2 into xmm2 (scalar low)
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm0, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm0
    vaddsd  %xmm0, %xmm2, %xmm2

.Lscalar_loop:
    cmp     %rdi, %rax
    jge     .Lrow_store

    vmovsd  (%r13,%rax,8), %xmm0
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm2, %xmm2

    vmulsd  %xmm3, %xmm0, %xmm1
    vaddsd  (%rcx,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rax,8)

    inc     %rax
    jmp     .Lscalar_loop

.Lrow_store:
    vmovsd  %xmm2, (%r8,%r12,8)

    lea     (%r13,%rdi,8), %r13         # advance row pointer by m doubles
    inc     %r12
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
