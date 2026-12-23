# heat3d.s — 3-D heat equation stencil, two-way (A->B, then B->A) per time step.
# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Element (i,j,k) at index (i*n + j)*n + k. Interior only: 1 <= i,j,k <= n-2.
# Update: X_{i,j,k} = 0.125*(sum of 6 neighbors) + 0.25*X_{i,j,k}
# (since c + 0.125*(S6 - 6c) = 0.125*S6 + 0.25*c).

    .section .rodata
    .align 8
.Leighth:
    .double 0.125
.Lquarter:
    .double 0.25

    .section .text
    .globl heat3d
    .type heat3d, @function

# Register plan (per STEP expansion):
#   %rsi = n        %rdi = m = n-2 (interior count per axis)
#   %r8  = n^2 * 8  (j-stride in bytes)
#   %r9  = n^3 * 8  (i-stride in bytes)
#   %r11 = n * 8    (row advance in bytes)
#   %r12 = i counter, %r13 = j counter
#   %rbx = source center pointer, %r14 = destination center pointer
#   %r10 = vector block counter, %rax = scalar tail counter
#   %xmm8 = {0.125, 0.125}, %xmm9 = {0.25, 0.25}

.macro STEP S, D
    # r8 = n*n*8
    mov  %rsi, %rax
    imul %rsi, %rax
    mov  %rax, %r8
    shl  $3, %r8
    # r9 = n*n*n*8
    imul %rsi, %rax
    shl  $3, %rax
    mov  %rax, %r9
    # r11 = n*8
    mov  %rsi, %r11
    shl  $3, %r11
    # rdi = m = n-2
    lea  -2(%rsi), %rdi

    # ---------------- i loop ----------------
    mov  $1, %r12
.Li_loop\@:
    # rbx = S + ((i*n)*n + 1*1)*8 ... pointer to (i, 1, 1)
    mov  %r12, %rax
    imul %rsi, %rax
    imul %rsi, %rax
    shl  $3, %rax
    lea  (\S, %rax, 1), %rbx
    add  %r11, %rbx
    add  $8, %rbx
    mov  \D, %r14
    add  %rax, %r14
    add  %r11, %r14
    add  $8, %r14

    # ---------------- j loop ----------------
    mov  $1, %r13
.Lj_loop\@:
    # vector blocks: nv = (n-2) >> 2, each block covers 4 interior k values
    mov  %rdi, %r10
    shr  $2, %r10
    test %r10, %r10
    jz   .Lvec_done\@
.Lk_vec\@:
    movups (%rbx), %xmm0              # center c[k..k+3]
    movups -8(%rbx), %xmm1            # A[k-1..k+2]
    movups 8(%rbx), %xmm2             # A[k+1..k+4]
    movups (%rbx, %r8, 1), %xmm3      # j+1 plane
    movups -8(%rbx, %r8), %xmm4       # j-1 plane
    movups (%rbx, %r9, 1), %xmm5      # i+1 plane
    movups -8(%rbx, %r9), %xmm6       # i-1 plane
    addpd %xmm2, %xmm1                # k neighbors
    addpd %xmm4, %xmm3                # j neighbors
    addpd %xmm6, %xmm5                # i neighbors
    addpd %xmm3, %xmm1
    addpd %xmm5, %xmm1                # S6 = sum of six neighbors
    mulpd %xmm8, %xmm1                # *0.125
    mulpd %xmm9, %xmm0                # center * 0.25
    addpd %xmm1, %xmm0
    movups %xmm0, (%r14)
    add  $32, %rbx
    add  $32, %r14
    dec  %r10
    jnz  .Lk_vec\@
.Lvec_done\@:
    # scalar tail: rem = (n-2) & 3 interior points
    mov  %rdi, %rax
    and  $3, %rax
    test %rax, %rax
    jz   .Lsca_done\@
.Lk_sca\@:
    movsd (%rbx), %xmm0
    movsd -8(%rbx), %xmm1
    movsd 8(%rbx), %xmm2
    movsd (%rbx, %r8, 1), %xmm3
    movsd -8(%rbx, %r8), %xmm4
    movsd (%rbx, %r9, 1), %xmm5
    movsd -8(%rbx, %r9), %xmm6
    addsd %xmm2, %xmm1
    addsd %xmm4, %xmm3
    addsd %xmm6, %xmm5
    addsd %xmm3, %xmm1
    addsd %xmm5, %xmm1
    mulsd %xmm8, %xmm1
    mulsd %xmm9, %xmm0
    addsd %xmm1, %xmm0
    movsd %xmm0, (%r14)
    add  $8, %rbx
    add  $8, %r14
    dec  %rax
    jnz  .Lk_sca\@
.Lsca_done\@:
    # advance to next j row
    add  %r11, %rbx
    add  %r11, %r14
    inc  %r13
    cmp  %rdi, %r13
    jle  .Lj_loop\@
    # next i
    inc  %r12
    cmp  %rdi, %r12
    jle  .Li_loop\@
.endm

heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %rbp                   # tsteps
    test %rbp, %rbp
    jz   .Ldone

    # build constant vectors once
    movsd .Leighth(%rip), %xmm8
    movsd .Lquarter(%rip), %xmm9
    shufpd $0, %xmm8, %xmm8           # xmm8 = {0.125, 0.125}
    shufpd $0, %xmm9, %xmm9           # xmm9 = {0.25, 0.25}

.Ltime_loop:
    STEP %rdx, %rcx                   # B = stencil(A)
    STEP %rcx, %rdx                   # A = stencil(B)
    dec  %rbp
    jnz  .Ltime_loop

.Ldone:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

.size heat3d, .-heat3d
