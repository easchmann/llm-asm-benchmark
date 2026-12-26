    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#   rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta, rcx=C, r8=A, r9=B

gemm:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Stash sizes
    mov     %rdi, %r10          # ni
    mov     %rsi, %r11          # nj
    mov     %rdx, %r12          # nk

    test    %r10, %r10
    jle     .Ldone
    test    %r11, %r11
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm14  # alpha
    vbroadcastsd %xmm1, %ymm15  # beta

    mov     %rcx, %r13          # Crow = C
    mov     %r8,  %r14          # Arow = A

    # byte strides
    mov     %r11, %rbx
    shl     $3, %rbx            # njb = nj*8  (C row stride, B row stride)

.Lrow_loop:
    # ---- Phase 1: C[i][*] *= beta ----
    xor     %rax, %rax          # j index
    mov     %r11, %rdi
    and     $-4, %rdi           # nj4 = nj & ~3
    cmp     $0, %rdi
    je      .Lscale_tail
.Lscale4:
    vmulpd  (%r13,%rax,8), %ymm15, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lscale4
.Lscale_tail:
    cmp     %r11, %rax
    jae     .Lscale_done
.Lscale1:
    vmulsd  (%r13,%rax,8), %xmm15, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    add     $1, %rax
    cmp     %r11, %rax
    jb      .Lscale1
.Lscale_done:

    # ---- Phase 2: for k: C[i][*] += alpha*A[i][k]*B[k][*] ----
    test    %r12, %r12
    jle     .Lrow_next

    mov     %r9, %r15           # Brow = B
    xor     %r8, %r8            # k = 0

.Lk_loop:
    vmovsd  (%r14,%r8,8), %xmm0        # A[i][k]
    vmulsd  %xmm14, %xmm0, %xmm0       # alpha*A[i][k]
    vbroadcastsd %xmm0, %ymm13

    xor     %rax, %rax
    mov     %r11, %rdi
    and     $-8, %rdi                  # nj8
    test    %rdi, %rdi
    je      .Lk4
.Lk8:
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd 32(%r15,%rax,8), %ymm1
    vmovupd (%r13,%rax,8), %ymm2
    vmovupd 32(%r13,%rax,8), %ymm3
    vfmadd231pd %ymm13, %ymm0, %ymm2
    vfmadd231pd %ymm13, %ymm1, %ymm3
    vmovupd %ymm2, (%r13,%rax,8)
    vmovupd %ymm3, 32(%r13,%rax,8)
    add     $8, %rax
    cmp     %rdi, %rax
    jb      .Lk8
.Lk4:
    mov     %r11, %rdi
    and     $-4, %rdi
    cmp     %rdi, %rax
    jae     .Lk1_check
.Lk4_loop:
    vmovupd (%r15,%rax,8), %ymm0
    vmovupd (%r13,%rax,8), %ymm2
    vfmadd231pd %ymm13, %ymm0, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)
    add     $4, %rax
    cmp     %rdi, %rax
    jb      .Lk4_loop
.Lk1_check:
    cmp     %r11, %rax
    jae     .Lk_next
.Lk1:
    vmovsd  (%r15,%rax,8), %xmm0
    vmovsd  (%r13,%rax,8), %xmm2
    vfmadd231sd %xmm13, %xmm0, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    add     $1, %rax
    cmp     %r11, %rax
    jb      .Lk1

.Lk_next:
    add     %rbx, %r15                 # Brow += nj*8
    add     $1, %r8
    cmp     %r12, %r8
    jb      .Lk_loop

.Lrow_next:
    add     %rbx, %r13                 # Crow += nj*8
    lea     (,%r12,8), %rax
    add     %rax, %r14                 # Arow += nk*8
    dec     %r10
    jnz     .Lrow_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
