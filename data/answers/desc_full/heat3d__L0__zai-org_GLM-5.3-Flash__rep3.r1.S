# heat3d - 3D heat equation stencil kernel
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
# AT&T syntax, x86-64 System V, GNU assembler.
# Uses AVX (256-bit) for the inner k-loop, SSE2 scalars for the remainder.
#
# For each timestep:
#   B[i][j][k] = 0.125*(A[i+1][j][k] - 2*A[i][j][k] + A[i-1][j][k])
#              + 0.125*(A[i][j+1][k] - 2*A[i][j][k] + A[i][j-1][k])
#              + 0.125*(A[i][j][k+1] - 2*A[i][j][k] + A[i][j][k-1])
#              + A[i][j][k]
#   then the same with the roles of A and B swapped.
# Boundary elements are never written.

    .section .rodata
    .p2align 3
.LC125:
    .quad 0x3fc0000000000000        # double 0.125

    .text
    .p2align 4
    .globl heat3d
    .type heat3d, @function
heat3d:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $8, %rsp

    mov  %rdi, %rbx                 # tsteps counter
    mov  %rsi, %r12                 # n
    mov  %rdx, %r13                 # A
    mov  %rcx, %r14                 # B

.Lt_loop:
    test %rbx, %rbx
    jz   .Ldone

    mov  %r13, %rdi                 # src = A
    mov  %r14, %rsi                 # dst = B
    mov  %r12, %rdx                 # n
    call .Lapply                    # B = stencil(A)

    mov  %r14, %rdi                 # src = B
    mov  %r13, %rsi                 # dst = A
    mov  %r12, %rdx                 # n
    call .Lapply                    # A = stencil(B)

    dec  %rbx
    jmp  .Lt_loop

.Ldone:
    vzeroupper
    add  $8, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

# ------------------------------------------------------------------------
# Local stencil application:
#   dst(i,j,k) = 0.125*(src(i+1,j,k) - 2*src(i,j,k) + src(i-1,j,k))
#              + 0.125*(src(i,j+1,k) - 2*src(i,j,k) + src(i,j-1,k))
#              + 0.125*(src(i,j,k+1) - 2*src(i,j,k) + src(i,j,k-1))
#              + src(i,j,k)
# for 1 <= i,j,k <= n-2. Boundaries of dst untouched.
#
# Entry: rdi = src, rsi = dst, rdx = n
# Preserves rbx, rbp, r12-r15 (heat3d's state); clobbers the rest.
# ------------------------------------------------------------------------
    .p2align 4
.Lapply:
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    movsd .LC125(%rip), %xmm5       # 0.125 constant (scalar)
    vbroadcastsd %xmm5, %ymm14      # 0.125 constant (vector, AVX2 form)

    # Strides and trip counts
    mov  %rdx, %r9
    shl  $3, %r9                    # r9 = s1 = n*8         (j stride, bytes)
    mov  %rdx, %r8
    imul %rdx, %r8
    shl  $3, %r8                    # r8 = s2 = n*n*8       (i stride, bytes)
    lea  -2(%rdx), %r10             # r10 = m = n-2         (interior count)
    mov  %r9, %rdx
    imul %r10, %rdx                 # m * s1
    neg  %rdx
    add  %r8, %rdx                  # rdx = delta = s2 - m*s1 (= 16n > 0)

    # rbx = p : src pointer to element (i=1, j=1, k=1)
    lea  (%rdi,%r8), %rax
    lea  (%rax,%r9), %rbx
    add  $8, %rbx
    # rbp = q : dst pointer to element (i=1, j=1, k=1)
    lea  (%rsi,%r8), %rax
    lea  (%rax,%r9), %rbp
    add  $8, %rbp

    mov  %r10, %rcx                 # i loop counter
    test %rcx, %rcx
    jz   .Lapply_done

.Li_loop:
    mov  %r10, %rsi                 # scalar remainder = m & 3
    and  $3, %rsi
    mov  %r10, %rdi                 # j loop counter

.Lj_loop:
    # Materialize row pointers for the current (i, j):
    lea  (%rbx,%r8), %r12           # r12 = p + s2   (i+1 row)
    mov  %rbx, %r13
    sub  %r8, %r13                  # r13 = p - s2   (i-1 row)
    lea  (%rbx,%r9), %r14           # r14 = p + s1   (j+1 row)
    mov  %rbx, %r15
    sub  %r9, %r15                  # r15 = p - s1   (j-1 row)

    mov  %r10, %r11
    shr  $2, %r11                   # r11 = number of 4-wide vector chunks
    xor  %eax, %eax                 # rax = byte offset of k into the row
    test %r11, %r11
    jz   .Lk_scalar

.Lk_vec:
    vmovupd (%rbx,%rax), %ymm0          # c     = A(i,j,k..k+3)
    vaddpd  %ymm0, %ymm0, %ymm1         # 2c
    # --- i direction term ---
    vmovupd (%r12,%rax), %ymm2          # A(i+1,j,k)
    vsubpd  %ymm1, %ymm2, %ymm2         # - 2c
    vaddpd  (%r13,%rax), %ymm2, %ymm2   # + A(i-1,j,k)
    vmulpd  %ymm14, %ymm2, %ymm2        # * 0.125
    # --- j direction term ---
    vmovupd (%r14,%rax), %ymm3          # A(i,j+1,k)
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%r15,%rax), %ymm3, %ymm3   # + A(i,j-1,k)
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2         # t1 + t2
    # --- k direction term ---
    vmovupd 8(%rbx,%rax), %ymm3         # A(i,j,k+1)
    vsubpd  %ymm1, %ymm3, %ymm3
    vaddpd  -8(%rbx,%rax), %ymm3, %ymm3 # + A(i,j,k-1)
    vmulpd  %ymm14, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2         # + t3
    vaddpd  %ymm0, %ymm2, %ymm2         # + c
    vmovupd %ymm2, (%rbp,%rax)          # B(i,j,k..k+3) = result
    add  $32, %rax
    dec  %r11
    jne  .Lk_vec

.Lk_scalar:
    mov  %rsi, %r11
    test %r11, %r11
    jz   .Lk_end

.Lk_scal:
    movsd   (%rbx,%rax), %xmm0          # c
    movsd   %xmm0, %xmm1
    addsd   %xmm0, %xmm1                # 2c
    movsd   (%r12,%rax), %xmm2          # A(i+1,j,k)
    subsd   %xmm1, %xmm2
    addsd   (%r13,%rax), %xmm2
    mulsd   %xmm5, %xmm2
    movsd   (%r14,%rax), %xmm3          # A(i,j+1,k)
    subsd   %xmm1, %xmm3
    addsd   (%r15,%rax), %xmm3
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    movsd   8(%rbx,%rax), %xmm3         # A(i,j,k+1)
    subsd   %xmm1, %xmm3
    addsd   -8(%rbx,%rax), %xmm3
    mulsd   %xmm5, %xmm3
    addsd   %xmm3, %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rbp,%rax)
    add  $8, %rax
    dec  %r11
    jne  .Lk_scal

.Lk_end:
    add  %r9, %rbx                  # p += s1   (next j)
    add  %r9, %rbp                  # q += s1
    dec  %rdi
    jne  .Lj_loop

    add  %rdx, %rbx                 # p += delta  (next i, back to j=1)
    add  %rdx, %rbp                 # q += delta
    dec  %rcx
    jne  .Li_loop

.Lapply_done:
    vzeroupper
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbx
    pop  %rbp
    ret

    .size heat3d, .-heat3d
