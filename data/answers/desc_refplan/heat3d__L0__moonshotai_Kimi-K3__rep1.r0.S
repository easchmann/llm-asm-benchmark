    .text
    .globl  heat3d
    .type   heat3d, @function

# void heat3d(long tsteps /*rdi*/, long n /*rsi*/, double *A /*rdx*/, double *B /*rcx*/)
#
# Each of the 2*tsteps half-steps sweeps the interior once: it reads only
# from the current source (rdx) and writes only the interior of the current
# destination (rcx); then rdx/rcx are swapped.  First half-step is A -> B,
# second is B -> A, exactly matching the C loops; boundary elements are
# never stored.

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    add     %rdi, %rdi                     # rdi = 2*tsteps half-steps
    mov     %rsi, %r15
    imul    %r15, %r15                     # n*n
    shl     $3, %r15                       # r15 = 8*n*n = bytes per i-plane
    vbroadcastsd .Lc0125(%rip), %ymm15     # 0.125 in all lanes

.Lhalfstep:
    lea     -2(%rsi), %r8                  # i = n-2
.Li:
    lea     -2(%rsi), %r9                  # j = n-2
.Lj:
    # rax/r14 = source/destination line (i, j, 0) = base + 8*((i*n+j)*n)
    mov     %r8, %r10
    imul    %rsi, %r10                     # i*n
    add     %r9, %r10                      # i*n + j
    imul    %rsi, %r10                     # (i*n + j)*n
    lea     (%rdx,%r10,8), %rax            # source line (i, j, .)
    lea     (%rcx,%r10,8), %r14            # destination line (i, j, .)
    mov     %rsi, %r10
    shl     $3, %r10                       # r10 = 8*n
    mov     %rax, %rbx
    sub     %r15, %rbx                     # line (i-1, j, .)
    mov     %rax, %rbp
    add     %r15, %rbp                     # line (i+1, j, .)
    mov     %rax, %r12
    sub     %r10, %r12                     # line (i, j-1, .)
    mov     %rax, %r13
    add     %r10, %r13                     # line (i, j+1, .)

    # r11 = end of the vector part over k: 1 + ((n-2) & -4)
    lea     -2(%rsi), %r11
    and     $-4, %r11
    add     $1, %r11

    mov     $1, %r10                       # k = 1
    cmp     %r11, %r10
    jae     .Lkscal_entry

    # vector part: 4 lanes along k
.Lkvec:
    vmovupd (%rax,%r10,8), %ymm0           # c
    vaddpd  %ymm0, %ymm0, %ymm2            # 2*c
    vmovupd (%rbp,%r10,8), %ymm3
    vmovupd (%rbx,%r10,8), %ymm4
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3            # d_i = (x[i+1]-2c) + x[i-1]
    vmovupd (%r13,%r10,8), %ymm4
    vmovupd (%r12,%r10,8), %ymm5
    vsubpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4            # d_j
    vmovupd 8(%rax,%r10,8), %ymm1
    vmovupd -8(%rax,%r10,8), %ymm5
    vsubpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1            # d_k
    vmulpd  %ymm15, %ymm3, %ymm3           # 0.125*d_i
    vmulpd  %ymm15, %ymm4, %ymm4           # 0.125*d_j
    vmulpd  %ymm15, %ymm1, %ymm1           # 0.125*d_k
    vaddpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3            # + c
    vmovupd %ymm3, (%r14,%r10,8)
    add     $4, %r10
    cmp     %r11, %r10
    jb      .Lkvec

.Lkscal_entry:
    lea     -1(%rsi), %r11                 # scalar loop: k < n-1
    cmp     %r11, %r10
    jae     .Lkdone
    # scalar remainder, same formula and same operation order
.Lkscal:
    vmovsd  (%rax,%r10,8), %xmm0           # c
    vaddsd  %xmm0, %xmm0, %xmm2            # 2*c
    vmovsd  (%rbp,%r10,8), %xmm3
    vmovsd  (%rbx,%r10,8), %xmm4
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3            # d_i
    vmovsd  (%r13,%r10,8), %xmm4
    vmovsd  (%r12,%r10,8), %xmm5
    vsubsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4            # d_j
    vmovsd  8(%rax,%r10,8), %xmm1
    vmovsd  -8(%rax,%r10,8), %xmm5
    vsubsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1            # d_k
    vmulsd  %xmm15, %xmm3, %xmm3
    vmulsd  %xmm15, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r10,8)
    add     $1, %r10
    cmp     %r11, %r10
    jb      .Lkscal
.Lkdone:
    dec     %r9
    jnz     .Lj
    dec     %r8
    jnz     .Li

    xchg    %rdx, %rcx                     # destination becomes next source
    dec     %rdi
    jnz     .Lhalfstep

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .align 8
.Lc0125:
    .double 0.125
