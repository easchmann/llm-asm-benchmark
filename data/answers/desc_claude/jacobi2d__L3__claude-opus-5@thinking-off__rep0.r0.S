    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeat tsteps times:
#   B[i][j] = 0.2*(A[i][j] + A[i][j-1] + A[i][j+1] + A[i+1][j] + A[i-1][j])
#   A[i][j] = 0.2*(B[i][j] + B[i][j-1] + B[i][j+1] + B[i+1][j] + B[i-1][j])
# for 1 <= i,j <= n-2.

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # n >= 3 guaranteed, tsteps >= 1 guaranteed.
    mov     %rdi, %r15          # r15 = tsteps counter
    mov     %rsi, %r14          # r14 = n

    # broadcast 0.2
    vbroadcastsd  cst_02(%rip), %ymm15

    # row stride in bytes = n*8
    mov     %r14, %r13
    shl     $3, %r13            # r13 = n*8

    # number of interior columns = n-2
    mov     %r14, %r12
    sub     $2, %r12            # r12 = n-2  (>= 1)

.Louter:
    # ---- pass 1: A -> B ----
    mov     %rdx, %rdi          # src = A
    mov     %rcx, %rsi          # dst = B
    call_sweep1:
    # inline sweep (no function calls allowed) -> use a macro-like block via jmp
    mov     $1, %rbx            # i = 1
.Lp1_row:
    mov     %r14, %rax
    sub     $1, %rax
    cmp     %rax, %rbx
    jge     .Lp1_done

    # row base offsets
    mov     %rbx, %rax
    imul    %r13, %rax          # i*n*8
    lea     (%rdi,%rax), %r8    # src + i*n   (center row)
    lea     (%rsi,%rax), %r9    # dst + i*n
    mov     %r8, %r10
    sub     %r13, %r10          # src + (i-1)*n  (up)
    mov     %r8, %r11
    add     %r13, %r11          # src + (i+1)*n  (down)

    xor     %rax, %rax          # j-1 index counter (0-based start)
    # we process j = 1 .. n-2 ; vector of 4 at a time
    mov     %r12, %rcx          # remaining columns
.Lp1_vec:
    cmp     $4, %rcx
    jb      .Lp1_tail
    # offsets: center at (j)*8 = (rax+1)*8
    lea     8(,%rax,8), %rdx    # byte offset of j
    vmovupd (%r8,%rdx), %ymm0           # A[i][j..j+3]
    vmovupd -8(%r8,%rdx), %ymm1         # left
    vmovupd 8(%r8,%rdx), %ymm2          # right
    vmovupd (%r10,%rdx), %ymm3          # up
    vmovupd (%r11,%rdx), %ymm4          # down
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdx)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp1_vec
.Lp1_tail:
    test    %rcx, %rcx
    jz      .Lp1_next
.Lp1_s:
    lea     8(,%rax,8), %rdx
    vmovsd  (%r8,%rdx), %xmm0
    vaddsd  -8(%r8,%rdx), %xmm0, %xmm0
    vaddsd  8(%r8,%rdx), %xmm0, %xmm0
    vaddsd  (%r10,%rdx), %xmm0, %xmm0
    vaddsd  (%r11,%rdx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdx)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp1_s
.Lp1_next:
    add     $1, %rbx
    jmp     .Lp1_row
.Lp1_done:

    # restore A/B pointers into rdx/rcx
    mov     %rdi, %rdx          # A
    mov     %rsi, %rcx          # B

    # ---- pass 2: B -> A ----
    mov     %rcx, %rdi          # src = B
    mov     %rdx, %rsi          # dst = A
    mov     $1, %rbx
.Lp2_row:
    mov     %r14, %rax
    sub     $1, %rax
    cmp     %rax, %rbx
    jge     .Lp2_done

    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%rdi,%rax), %r8
    lea     (%rsi,%rax), %r9
    mov     %r8, %r10
    sub     %r13, %r10
    mov     %r8, %r11
    add     %r13, %r11

    xor     %rax, %rax
    mov     %r12, %rcx
.Lp2_vec:
    cmp     $4, %rcx
    jb      .Lp2_tail
    lea     8(,%rax,8), %rdx
    vmovupd (%r8,%rdx), %ymm0
    vmovupd -8(%r8,%rdx), %ymm1
    vmovupd 8(%r8,%rdx), %ymm2
    vmovupd (%r10,%rdx), %ymm3
    vmovupd (%r11,%rdx), %ymm4
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdx)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp2_vec
.Lp2_tail:
    test    %rcx, %rcx
    jz      .Lp2_next
.Lp2_s:
    lea     8(,%rax,8), %rdx
    vmovsd  (%r8,%rdx), %xmm0
    vaddsd  -8(%r8,%rdx), %xmm0, %xmm0
    vaddsd  8(%r8,%rdx), %xmm0, %xmm0
    vaddsd  (%r10,%rdx), %xmm0, %xmm0
    vaddsd  (%r11,%rdx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rdx)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp2_s
.Lp2_next:
    add     $1, %rbx
    jmp     .Lp2_row
.Lp2_done:

    mov     %rsi, %rdx          # A
    mov     %rdi, %rcx          # B

    sub     $1, %r15
    jnz     .Louter

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
cst_02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
