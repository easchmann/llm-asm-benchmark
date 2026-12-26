# jacobi2d -- 5-point Jacobi stencil, two sweeps (A->B then B->A) per time step.
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX (256-bit).

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function

# Register usage:
#   rbx = time-step counter
#   rbp = 8*m  (byte offset of last interior column j = m)
#   r12 = source row cursor (A in phase 1, B in phase 2; swapped with xchg)
#   r13 = destination row cursor
#   r14 = row stride in bytes = 8*n
#   r15 = m = n - 2 (interior rows/columns)
#   rax = phase counter (2 per time step)
#   rcx = row counter per phase
#   r8  = number of full 4-double blocks per row
#   r10 = column byte offset jo = 8*j
#   rsi = source row i-1 (up), rdi = source row i+1 (down)
#   r11 = scratch
#   ymm4 = 0.2 vector, xmm5 = 0.2 scalar, ymm0/ymm1 = data
jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $8, %rsp                 # keep stack 16-byte aligned

    mov     %rdi, %rbx               # tsteps
    mov     %rsi, %r14
    shl     $3, %r14                 # stride = 8*n
    mov     %rdx, %r12               # src base = A
    mov     %rcx, %r13               # dst base = B
    lea     -2(%rsi), %r15           # m = n - 2
    lea     (,%r15,8), %rbp          # 8*m = byte offset of last interior column

    vbroadcastsd .LC0(%rip), %ymm4  # ymm4 = 0.2 (all lanes)
    vmovsd       .LC0(%rip), %xmm5  # xmm5 = 0.2 (scalar tail)

    test    %rbx, %rbx
    je      .Ldone

.Ltime:
    mov     $2, %rax                 # two phases per time step
.Lphase:
    # source row cursor starts at first interior row (i = 1)
    add     %r14, %r12
    add     %r14, %r13
    mov     %r15, %rcx               # row count = m
.Lrow:
    mov     %r12, %rsi
    sub     %r14, %rsi               # up row (i-1)
    mov     %r12, %rdi
    add     %r14, %rdi               # down row (i+1)
    mov     %r15, %r8
    shr     $2, %r8                  # full 4-double blocks = m >> 2
    mov     $8, %r10                 # jo for j = 1
    test    %r8, %r8
    je      .Ltail
.Lvec:
    # j .. j+3 all satisfy j+3 <= 4*(m>>2) <= m, so every load
    # (including center+8) stays inside the row's interior/valid columns.
    vmovupd (%r12,%r10), %ymm0       # center  A[i][j]
    vmovupd -8(%r12,%r10), %ymm1     # left    A[i][j-1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd 8(%r12,%r10), %ymm1      # right   A[i][j+1]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdi,%r10), %ymm1       # down    A[i+1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rsi,%r10), %ymm1       # up      A[i-1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vmulpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%r10)
    add     $32, %r10
    dec     %r8
    jne     .Lvec
.Ltail:
    cmp     %rbp, %r10               # jo > 8*m -> no remaining columns
    ja      .Lrowend
.Ltailloop:
    vmovsd  (%r12,%r10), %xmm0       # center
    vmovsd  -8(%r12,%r10), %xmm1     # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r12,%r10), %xmm1      # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rdi,%r10), %xmm1       # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%rsi,%r10), %xmm1       # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%r10)
    add     $8, %r10
    cmp     %rbp, %r10
    jbe     .Ltailloop
.Lrowend:
    add     %r14, %r12               # next interior row
    add     %r14, %r13
    dec     %rcx
    jne     .Lrow
    # cursors advanced (m+1) rows total; restore them to the base pointers
    lea     1(%r15), %r11
    imul    %r14, %r11               # (m+1)*stride
    sub     %r11, %r12
    sub     %r11, %r13
    xchg    %r12, %r13               # swap src/dst for the second phase
    dec     %rax
    jne     .Lphase                  # phase 2: read B, write A (swap back at end)
    dec     %rbx
    jne     .Ltime
.Ldone:
    vzeroupper
    add     $8, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    # NOTE: .size must appear while the current section is still .text;
    # putting it after the .rodata switch would make ". - jacobi2d"
    # mix addresses from two different sections (assembler error).
    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  32
.LC0:
    .double 0.2
