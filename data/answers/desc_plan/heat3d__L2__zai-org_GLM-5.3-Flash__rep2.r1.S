# heat3d - 3-D heat equation stencil, 2 passes per timestep (A->B, then B->A).
# GNU as, AT&T syntax, x86-64 System V. Uses AVX/AVX2 (no AVX-512).
# Per interior point (1<=i,j,k<=n-2):
#   dst = c + 0.125 * (((D_i + D_j) + D_k))
#   D_i = (A_{i+1,j,k} - 2c) + A_{i-1,j,k}, and likewise for j and k.
# The exact same add/sub/mul order is used in the vector and scalar paths.

    .text
    .globl heat3d
    .type  heat3d, @function
heat3d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                # keep rsp 16-byte aligned (cosmetic, no calls)

    # rdi = tsteps, rsi = n, rdx = A, rcx = B
    mov     %rdi, %rbp              # rbp = timestep counter
    mov     %rdx, %rbx              # rbx = current source base (starts at A)
    mov     %rcx, %r12              # r12 = current dest base   (starts at B)

    mov     %rsi, %r11
    shl     $3, %r11                # r11 = 8*n   (j stride)
    mov     %rsi, %r10
    shl     $3, %r10
    imul    %rsi, %r10              # r10 = 8*n*n (i stride)
    lea     -2(%rsi), %r8           # r8  = n-2  (i/j loop limit = interior count K)
    mov     %r8, %r9
    shr     $2, %r9                 # r9  = K/4  full 4-double blocks per row
    mov     %r10, %r14
    neg     %r14                    # r14 = -8*n*n (negative i stride)

    # 0.125 broadcast into all lanes. The low lane (xmm8) doubles as the
    # scalar constant for the tail loop. Loading a vector broadcast only;
    # never load into xmm8 afterwards (it would zero the upper ymm8 lanes).
    vbroadcastsd .Lc125(%rip), %ymm8

.Ltimestep:
    mov     $2, %edi                # two passes per timestep
.Lpass:
    mov     $1, %r15d               # i = 1
.Li_loop:
    mov     $1, %r13d               # j = 1
.Lj_loop:
    # per-row pointers: base + i*8n^2 + j*8n + 8  (element k=1)
    mov     %r15, %rcx
    imul    %r10, %rcx
    mov     %r13, %rax
    imul    %r11, %rax
    add     %rcx, %rax              # rax = byte offset of row
    lea     8(%rbx,%rax), %rsi     # rsi = source center (k=1)
    lea     8(%r12,%rax), %rdx     # rdx = dest   center (k=1)

    mov     %r11, %rcx
    neg     %rcx                    # rcx = -8n for j-1 loads
    mov     %r9, %rax
    test    %rax, %rax
    jz      .Lno_vec
.Lvec_loop:
    vmovupd (%rsi), %ymm0           # c
    vmovupd (%rsi,%r10), %ymm1      # i+1
    vmovupd (%rsi,%r14), %ymm2      # i-1
    vmovupd (%rsi,%r11), %ymm3      # j+1
    vmovupd (%rsi,%rcx), %ymm4      # j-1
    vmovupd 8(%rsi), %ymm5          # k+1
    vmovupd -8(%rsi), %ymm6         # k-1
    vaddpd  %ymm0, %ymm0, %ymm7     # 2c (exact)
    vsubpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm1     # D_i
    vsubpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm4, %ymm3, %ymm3     # D_j
    vsubpd  %ymm7, %ymm5, %ymm5
    vaddpd  %ymm6, %ymm5, %ymm5     # D_k
    vaddpd  %ymm3, %ymm1, %ymm1     # D_i + D_j
    vaddpd  %ymm5, %ymm1, %ymm1     # + D_k
    vmulpd  %ymm8, %ymm1, %ymm1     # * 0.125
    vaddpd  %ymm1, %ymm0, %ymm0     # + c
    vmovupd %ymm0, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rax
    jnz     .Lvec_loop
.Lno_vec:
    # scalar tail: (n-2) & 3 elements
    mov     %r11, %rax
    neg     %rax                    # rax = -8n for j-1 loads
    mov     %r8, %rcx
    and     $3, %rcx                # tail count
    jz      .Lrow_done
.Ltail_loop:
    vmovsd  (%rsi), %xmm0           # c
    vmovsd  (%rsi,%r10), %xmm1      # i+1
    vmovsd  (%rsi,%r14), %xmm2      # i-1
    vmovsd  (%rsi,%r11), %xmm3      # j+1
    vmovsd  (%rsi,%rax), %xmm4      # j-1
    vmovsd  8(%rsi), %xmm5          # k+1
    vmovsd  -8(%rsi), %xmm6         # k-1
    vaddsd  %xmm0, %xmm0, %xmm7     # 2c (exact)
    vsubsd  %xmm7, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm1     # D_i
    vsubsd  %xmm7, %xmm3, %xmm3
    vaddsd  %xmm4, %xmm3, %xmm3     # D_j
    vsubsd  %xmm7, %xmm5, %xmm5
    vaddsd  %xmm6, %xmm5, %xmm5     # D_k
    vaddsd  %xmm3, %xmm1, %xmm1     # D_i + D_j
    vaddsd  %xmm5, %xmm1, %xmm1     # + D_k
    vmulsd  %xmm8, %xmm1, %xmm1     # * 0.125
    vaddsd  %xmm1, %xmm0, %xmm0     # + c
    vmovsd  %xmm0, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltail_loop
.Lrow_done:
    inc     %r13
    cmp     %r8, %r13
    jle     .Lj_loop
    inc     %r15
    cmp     %r8, %r15
    jle     .Li_loop
    xchg    %rbx, %r12              # swap source/dest for the second pass
    dec     %edi
    jnz     .Lpass
    dec     %rbp
    jnz     .Ltimestep

    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .section .rodata
    .align  32
.Lc125:
    .double 0.125
