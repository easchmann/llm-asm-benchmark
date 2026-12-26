# heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V.
# Uses only SSE2 + AVX1 instructions (no AVX-512, no FMA).

    .text
    .globl  heat3d
    .type   heat3d, @function

    .section .rodata
    .align  8
.LC0:   .double 0.125
.LC1:   .double 0.75

    .text
heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rsi, %rbx              # rbx = n
    mov     %rdi, %rbp              # rbp = tsteps
    mov     %rdx, %r12              # r12 = src (starts as A)
    mov     %rcx, %r13              # r13 = dst (starts as B)
    vbroadcastsd .LC0(%rip), %ymm8 # 0.125 (low lane xmm8 for scalar tail)
    vbroadcastsd .LC1(%rip), %ymm9 # 0.75  (low lane xmm9 for scalar tail)

.Ltime_loop:
    mov     $2, %rdi                # two half-steps per timestep
.Lhalf:
    # plane stride P = 8*n*n
    mov     %rbx, %rax
    imul    %rax, %rax
    shl     $3, %rax                # rax = P
    # row stride R = 8*n
    mov     %rbx, %rdx
    shl     $3, %rdx                # rdx = R

    lea     (%r12,%rax), %r15
    mov     %r15, %r14              # r14 = src + P       (row (1,0))
    add     %rdx, %r15              # r15 = src + P + R   (row (1,1))
    lea     (%r15,%rdx), %r9        # r9  = src + P + 2R  (row (1,2))
    lea     (%r12,%rdx), %r10       # r10 = src + R       (row (0,1))
    lea     (%r15,%rax), %r11       # r11 = src + 2P + R  (row (2,1))
    lea     (%r13,%rax), %rsi
    add     %rdx, %rsi              # rsi = dst + P + R   (dst row (1,1))

    # i-loop: rdx = n-2 iterations (rdx currently = R; overwrite it)
    mov     %rbx, %rdx
    sub     $2, %rdx
    test    %rdx, %rdx
    jle     .Lhalf_done

.Li_loop:
    # j-loop: rcx = n-2 iterations
    mov     %rbx, %rcx
    sub     $2, %rcx
.Lj_loop:
    # r8 = byte offset of k=1 within the row
    mov     $8, %r8

    # ---- vector part: full = (n-2) >> 2 iterations of 4 doubles ----
    mov     %rbx, %rax
    sub     $2, %rax
    shr     $2, %rax
    test    %rax, %rax
    jz      .Lk_tail
.Lk_vec:
    vmovupd (%r15,%r8), %ymm0       # center
    vmovupd -8(%r15,%r8), %ymm1     # A[i][j][k-1 .. k+2]
    vmovupd 8(%r15,%r8), %ymm2      # A[i][j][k+1 .. k+4]
    vaddpd  %ymm1, %ymm2, %ymm4     # k-axis neighbours, per lane
    vaddpd  (%r14,%r8), %ymm4, %ymm4   # j-1
    vaddpd  (%r9, %r8), %ymm4, %ymm4   # j+1
    vaddpd  (%r10,%r8), %ymm4, %ymm4   # i-1
    vaddpd  (%r11,%r8), %ymm4, %ymm4   # i+1
    vmulpd  %ymm8, %ymm4, %ymm4        # 0.125 * sum(neighbours)
    vmulpd  %ymm9, %ymm0, %ymm0        # 0.75 * center
    vaddpd  %ymm0, %ymm4, %ymm4        # NOTE: add, not subtract!
                                       # result = 0.125*sum6 + 0.75*center
    vmovupd %ymm4, (%rsi,%r8)
    add     $32, %r8
    dec     %rax
    jnz     .Lk_vec

    # ---- scalar tail: (n-2) & 3 doubles ----
.Lk_tail:
    mov     %rbx, %rax
    sub     $2, %rax
    and     $3, %rax
    test    %rax, %rax
    jz      .Lrow_done
.Lk_tloop:
    movsd   -8(%r15,%r8), %xmm1     # k-1
    movsd   8(%r15,%r8), %xmm2      # k+1
    addsd   %xmm2, %xmm1
    addsd   (%r14,%r8), %xmm1       # j-1
    addsd   (%r9, %r8), %xmm1       # j+1
    addsd   (%r10,%r8), %xmm1       # i-1
    addsd   (%r11,%r8), %xmm1       # i+1
    mulsd   %xmm8, %xmm1            # 0.125 * sum(neighbours)
    movsd   (%r15,%r8), %xmm0       # center
    mulsd   %xmm9, %xmm0            # 0.75 * center
    addsd   %xmm0, %xmm1            # NOTE: add, not subtract!
    movsd   %xmm1, (%rsi,%r8)
    add     $8, %r8
    dec     %rax
    jnz     .Lk_tloop

    # ---- advance all six row pointers by one row (R = 8n) ----
.Lrow_done:
    mov     %rbx, %rax
    shl     $3, %rax                # R
    add     %rax, %r15
    add     %rax, %r14
    add     %rax, %r9
    add     %rax, %r10
    add     %rax, %r11
    add     %rax, %rsi
    dec     %rcx
    jnz     .Lj_loop

    # ---- advance all six row pointers by 2R (collapse last-j
    #      overshoot + plane advance) ----
    mov     %rbx, %rax
    shl     $4, %rax                # 2R
    add     %rax, %r15
    add     %rax, %r14
    add     %rax, %r9
    add     %rax, %r10
    add     %rax, %r11
    add     %rax, %rsi
    dec     %rdx
    jnz     .Li_loop

.Lhalf_done:
    xchg    %r12, %r13              # swap src and dst for the next half-step
    dec     %rdi
    jnz     .Lhalf
    dec     %rbp
    jnz     .Ltime_loop

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   heat3d, .-heat3d
