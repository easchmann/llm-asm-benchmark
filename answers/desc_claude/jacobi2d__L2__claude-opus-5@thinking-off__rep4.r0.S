    .text
    .globl jacobi2d
    .type   jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Persistent registers inside the time loop:
#   r15 = remaining tsteps
#   r14 = n
#   r13 = n*8                (row stride in bytes)
#   r12 = n-2                (interior elements per row)
#   rax = pointer to A
#   r8  = pointer to B
#   ymm15 = { 0.2, 0.2, 0.2, 0.2 }
#
# Per-sweep scratch:
#   r9  = src base, r10 = dst base
#   rdi = row i-1 of src, rbx = row i of src, rsi = row i+1 of src
#   r11 = row i of dst
#   rdx = remaining interior rows
#   rcx = byte offset of current j, rbp = remaining elements in row

# One full sweep: dst[i][j] = 0.2*(src[i][j] + src[i][j-1] + src[i][j+1]
#                                  + src[i-1][j] + src[i+1][j])
# for 1 <= i,j <= n-2.  Borders of dst are untouched.
.macro SWEEP tag
    mov     %r14, %rdx
    sub     $2, %rdx                    # interior row count (>= 1 since n >= 3)

    mov     %r9,  %rdi                  # src row 0      (i-1 for i=1)
    lea     (%r9,%r13), %rbx            # src row 1      (i   for i=1)
    lea     (%rbx,%r13), %rsi           # src row 2      (i+1 for i=1)
    lea     (%r10,%r13), %r11           # dst row 1

.Lrow\tag:
    mov     $8, %rcx                    # byte offset of j = 1
    mov     %r12, %rbp                  # elements left in this row

    cmp     $4, %rbp
    jl      .Lscalar\tag

.Lvec\tag:
    vmovupd (%rbx,%rcx), %ymm0          # src[i][j]
    vmovupd -8(%rbx,%rcx), %ymm1        # src[i][j-1]
    vmovupd 8(%rbx,%rcx), %ymm2         # src[i][j+1]
    vmovupd (%rdi,%rcx), %ymm3          # src[i-1][j]
    vmovupd (%rsi,%rcx), %ymm4          # src[i+1][j]
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rcx)          # dst[i][j]

    add     $32, %rcx
    sub     $4, %rbp
    cmp     $4, %rbp
    jge     .Lvec\tag

.Lscalar\tag:
    test    %rbp, %rbp
    jle     .Lrowend\tag

.Lsc\tag:
    vmovsd  (%rbx,%rcx), %xmm0
    vaddsd  -8(%rbx,%rcx), %xmm0, %xmm0
    vaddsd  8(%rbx,%rcx), %xmm0, %xmm0
    vaddsd  (%rdi,%rcx), %xmm0, %xmm0
    vaddsd  (%rsi,%rcx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rcx)

    add     $8, %rcx
    sub     $1, %rbp
    jg      .Lsc\tag

.Lrowend\tag:
    add     %r13, %rdi
    add     %r13, %rbx
    add     %r13, %rsi
    add     %r13, %r11
    sub     $1, %rdx
    jg      .Lrow\tag
.endm

jacobi2d:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi
    jle     .Ldone
    cmp     $3, %rsi
    jl      .Ldone

    vbroadcastsd .Lc02(%rip), %ymm15

    mov     %rdi, %r15                  # tsteps
    mov     %rsi, %r14                  # n
    mov     %r14, %r13
    shl     $3, %r13                    # n*8 bytes per row
    mov     %r14, %r12
    sub     $2, %r12                    # n-2 interior elements per row

    mov     %rdx, %rax                  # A
    mov     %rcx, %r8                   # B

.Ltstep:
    # Phase 1: B = stencil(A)
    mov     %rax, %r9
    mov     %r8,  %r10
    SWEEP   ab

    # Phase 2: A = stencil(B)
    mov     %r8,  %r9
    mov     %rax, %r10
    SWEEP   ba

    sub     $1, %r15
    jg      .Ltstep

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   jacobi2d, .-jacobi2d

    .section .rodata
    .align  8
.Lc02:
    .quad   0x3FC999999999999A          # 0.2 (nearest double)
    .section .note.GNU-stack,"",@progbits
