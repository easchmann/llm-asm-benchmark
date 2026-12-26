# jacobi2d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64
# args: rdi = tsteps, rsi = n, rdx = A, rcx = B

    .text
    .globl jacobi2d
    .type  jacobi2d, @function
    .p2align 4
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %r8               # r8 = n
    shl     $3, %r8                 # r8 = row stride in bytes (n*8)
    mov     %rdx, %rbx              # rbx = src = A
    mov     %rcx, %r12              # r12 = dst = B

    vbroadcastsd .Lc02(%rip), %ymm4 # ymm4 = 0.2 in all lanes (AVX2 broadcast)

    # Each time step: one sweep A->B, then one sweep B->A.
    # The two sweeps are identical with src/dst exchanged, so we use a
    # sweep counter and swap the pointers after each sweep.
.Ltstep:
    mov     $2, %r9d                # 2 sweeps per time step
.Lsweeploop:
    mov     %r8, %rcx
    sub     $8, %rcx                # rcx = vecend = (n-1)*8: interior bytes span [8, vecend)
    lea     -32(%rcx), %r10         # r10 = vector loop limit: off <= vecend-32
    lea     -2(%rsi), %rbp          # rbp = n-2 interior rows

    # Row pointers for i = 1:
    mov     %rbx, %rax              # rax = up row    = src + (i-1)*stride
    lea     (%rbx,%r8), %r13        # r13 = center row= src + i*stride
    lea     (%rbx,%r8,2), %r15      # r15 = down row  = src + (i+1)*stride
    lea     (%r12,%r8), %r14        # r14 = dst row   = dst + i*stride

    # For rows i = 1 .. n-2:
    #   dst[i][j] = 0.2*(src[i][j] + src[i-1][j] + src[i+1][j]
    #                            + src[i][j-1] + src[i][j+1]),  j = 1..n-2
.Lrowloop:
    mov     $8, %edx                # rdx = byte offset of column j=1
.Lvloop:
    cmp     %r10, %rdx              # while (off <= vecend-32) do 4 columns
    jg      .Ltail
    vmovupd (%r13,%rdx), %ymm0      # center
    vmovupd -8(%r13,%rdx), %ymm1    # left
    vmovupd 8(%r13,%rdx), %ymm2     # right
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  (%rax,%rdx), %ymm0, %ymm0   # up
    vaddpd  (%r15,%rdx), %ymm0, %ymm0   # down
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r14,%rdx)
    add     $32, %rdx
    jmp     .Lvloop

.Ltail:                             # scalar remainder (columns off..vecend-8)
    cmp     %rcx, %rdx
    jge     .Lrowdone
    movsd   (%r13,%rdx), %xmm0
    addsd   -8(%r13,%rdx), %xmm0
    addsd   8(%r13,%rdx), %xmm0
    addsd   (%rax,%rdx), %xmm0
    addsd   (%r15,%rdx), %xmm0
    mulsd   %xmm4, %xmm0
    movsd   %xmm0, (%r14,%rdx)
    add     $8, %rdx
    jmp     .Ltail

.Lrowdone:
    add     %r8, %rax               # advance all row pointers by one row
    add     %r8, %r13
    add     %r8, %r15
    add     %r8, %r14
    dec     %rbp
    jnz     .Lrowloop

    # Swap src and dst (rbx <-> r12); after two sweeps the original
    # assignment (src=A, dst=B) is restored for the next time step.
    mov     %rbx, %r11
    mov     %r12, %rbx
    mov     %r11, %r12
    dec     %r9
    jnz     .Lsweeploop
    dec     %rdi
    jnz     .Ltstep

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .size jacobi2d, .-jacobi2d
