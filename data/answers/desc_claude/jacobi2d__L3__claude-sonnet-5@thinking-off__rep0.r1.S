# void jacobi2d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i][j] = 0.2*(A[i][j]+A[i][j-1]+A[i][j+1]+A[i-1][j]+A[i+1][j])  for interior i,j
#   A[i][j] = 0.2*(B[i][j]+B[i][j-1]+B[i][j+1]+B[i-1][j]+B[i+1][j])  for interior i,j

    .text
    .globl jacobi2d
    .type jacobi2d,@function

jacobi2d:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $3, %rsi
    jl      .Ldone

    mov     %rdi, %r15          # r15 = tsteps
    mov     %rsi, %r14          # r14 = n
    mov     %rdx, %r12          # r12 = A pointer
    mov     %rcx, %r13          # r13 = B pointer

    # constant 0.2 broadcast into ymm0
    mov     $0x3FC999999999999A, %rax   # double 0.2 bit pattern
    movq    %rax, %xmm0
    vbroadcastsd %xmm0, %ymm0

    test    %r15, %r15
    jz      .Ldone

.Ltstep_loop:
    # ---- pass 1: B = f(A) ----
    mov     %r12, %r8            # src = A
    mov     %r13, %r9            # dst = B
    call    .Ldo_pass

    # ---- pass 2: A = f(B) ----
    mov     %r13, %r8            # src = B
    mov     %r12, %r9            # dst = A
    call    .Ldo_pass

    dec     %r15
    jnz     .Ltstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

# ---------------------------------------------------------------
# .Ldo_pass: computes dst interior = f(src interior) for one full sweep
# Inputs: r8 = src base, r9 = dst base, r14 = n, ymm0 = 0.2 constant
# All scratch regs used here are saved/restored so r8,r9,r12..r15 stay intact.
# Loop variable i goes from 1 to n-2 inclusive.
# For each row, process j from 1 to n-2 inclusive, vectorized by 4 doubles,
# with scalar tail.
# ---------------------------------------------------------------
.Ldo_pass:
    push    %rbp
    push    %rbx
    push    %r10
    push    %r11
    push    %rsi
    push    %rdx
    push    %rcx
    push    %rax

    # limit = n-1 (valid indices i,j satisfy 1 <= idx < limit, i.e. idx <= n-2)
    lea     -1(%r14), %rbx       # rbx = n-1

    mov     $1, %r10             # r10 = i, starts at 1

.Lrow_loop:
    cmp     %rbx, %r10           # while i < n-1
    jge     .Lrow_done

    # compute i*n
    mov     %r10, %rax
    imul    %r14, %rax           # rax = i*n
    lea     (%r8,%rax,8), %rsi   # rsi = &src[i*n]      (current row src)
    lea     (%r9,%rax,8), %rdx   # rdx = &dst[i*n]      (current row dst)

    mov     %rax, %rbp
    sub     %r14, %rbp           # rbp = (i-1)*n
    lea     (%r8,%rbp,8), %rcx   # rcx = up row src

    mov     %rax, %rbp
    add     %r14, %rbp           # rbp = (i+1)*n
    lea     (%r8,%rbp,8), %r11   # r11 = down row src

    mov     $1, %rbp             # rbp = j, starts at 1

.Lcol_vec_loop:
    # need j+4 <= n-1  (i.e. j <= rbx-4)
    lea     -4(%rbx), %rax       # rax = n-5 (scratch, safe: rax not needed until next row)
    cmp     %rax, %rbp
    jg      .Lcol_scalar_loop

    vmovupd (%rsi,%rbp,8), %ymm1          # center
    vmovupd -8(%rsi,%rbp,8), %ymm2        # left  (j-1)
    vmovupd 8(%rsi,%rbp,8), %ymm3         # right (j+1)
    vmovupd (%rcx,%rbp,8), %ymm4          # up
    vmovupd (%r11,%rbp,8), %ymm5          # down

    vaddpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm3, %ymm1, %ymm1
    vaddpd  %ymm4, %ymm1, %ymm1
    vaddpd  %ymm5, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1

    vmovupd %ymm1, (%rdx,%rbp,8)

    add     $4, %rbp
    jmp     .Lcol_vec_loop

.Lcol_scalar_loop:
    cmp     %rbx, %rbp            # while j < n-1
    jge     .Lrow_next

    vmovsd  (%rsi,%rbp,8), %xmm1       # center
    vmovsd  -8(%rsi,%rbp,8), %xmm2     # left
    vmovsd  8(%rsi,%rbp,8), %xmm3      # right
    vmovsd  (%rcx,%rbp,8), %xmm4       # up
    vmovsd  (%r11,%rbp,8), %xmm5       # down

    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm3, %xmm1, %xmm1
    vaddsd  %xmm4, %xmm1, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1

    vmovsd  %xmm1, (%rdx,%rbp,8)

    inc     %rbp
    jmp     .Lcol_scalar_loop

.Lrow_next:
    inc     %r10
    jmp     .Lrow_loop

.Lrow_done:
    pop     %rax
    pop     %rcx
    pop     %rdx
    pop     %rsi
    pop     %r11
    pop     %r10
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d
