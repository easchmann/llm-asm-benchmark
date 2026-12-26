# bicg -- PolyBench-style kernel
#   s = A^T * r   (m doubles)
#   q = A   * p   (n doubles)
# A is n x m, row-major: A[i*m + j]
#
# GNU assembler, AT&T syntax, System V AMD64 ABI.
# Uses AVX/AVX2 only (no AVX-512, no FMA).

    .text
    .globl bicg
    .type  bicg, @function

bicg:
    push  %rbp
    mov   %rsp, %rbp
    push  %rbx
    push  %r12
    push  %r13
    push  %r14
    push  %r15
    sub   $32, %rsp                 # scratch space for the tail mask

    # ---- save arguments ----
    mov   %rdi, %r13                # m
    mov   %rsi, %r14                # n
    mov   %rcx, %r15                # s
    mov   %r9,  %r12                # p
    mov   16(%rbp), %rbx            # r (first stack argument)
    # %rdx = A (row cursor), %r8 = q (write cursor), %rcx/%rax = scratch

    vxorpd %ymm3, %ymm3, %ymm3      # all-zero vector

    # =================================================================
    # zero q (n doubles at %r8)
    # =================================================================
    mov   %r8,  %rcx
    mov   %r14, %rax
    shl   $3,  %rax                 # n*8 bytes
    xor   %r11d, %r11d              # mode flag: 0 = zeroing q
    jmp   .Lzbody

    # =================================================================
    # zero s (m doubles at %r15)
    # =================================================================
.Lzs:
    mov   %r15, %rcx
    mov   %r13, %rax
    shl   $3,  %rax                 # m*8 bytes
    mov   $1,  %r11d                # mode flag: 1 = zeroing s
.Lzbody:
    cmp   $32, %rax
    jb    .Lz16
    vmovupd %ymm3, (%rcx)
    add   $32, %rcx
    sub   $32, %rax
    jmp   .Lzbody
.Lz16:
    cmp   $16, %rax
    jb    .Lz8
    vmovups %xmm3, (%rcx)
    add   $16, %rcx
    sub   $16, %rax
    jmp   .Lz16
.Lz8:
    cmp   $8, %rax
    jb    .Lzdone
    vmovsd %xmm3, (%rcx)
    add   $8,  %rcx
    sub   $8,  %rax
    jmp   .Lz8
.Lzdone:
    test  %r11d, %r11d
    jz    .Lzs                      # just finished q, now zero s

    # =================================================================
    # build the 4-lane tail mask: lane i active iff i < (m & 3)
    # =================================================================
    mov   %r13, %rcx
    and   $3,   %rcx                # tail element count (0..3)
    mov   %rcx, %r11                # keep tail count for the main loop
    vmovups %ymm3, (%rsp)           # buffer = zeros
    mov   $-1, %rax
    test  %rcx, %rcx
    jz    .Lmask_ready
    mov   %rax, (%rsp)
    cmp   $1, %rcx
    je    .Lmask_ready
    mov   %rax, 8(%rsp)
    cmp   $2, %rcx
    je    .Lmask_ready
    mov   %rax, 16(%rsp)
.Lmask_ready:
    vmovups (%rsp), %ymm4           # ymm4 = element mask for the tail

    # =================================================================
    # main loop over rows j = 0 .. n-1
    #   s[i] += A[j][i] * r[j]      (for all i in 0..m-1)
    #   q[j]  = sum_i A[j][i] * p[i]
    # =================================================================
    xor   %r10d, %r10d              # j = 0
.Lrow:
    cmp   %r14, %r10
    jae   .Ldone

    lea   (%rbx,%r10,8), %rax
    vbroadcastsd (%rax), %ymm0      # ymm0 = r[j]  (broadcast)

    vxorpd %ymm5, %ymm5, %ymm5      # ymm5 = q accumulator

    mov   %r15, %rcx                # s cursor (restarts each row)
    mov   %r12, %rdi                # p cursor (restarts each row)
    mov   %r13, %rax
    shr   $2,  %rax                 # number of full 4-element groups

.Lfull:
    test  %rax, %rax
    jz    .Ltail
    vmovupd (%rdx), %ymm1           # ymm1 = A[j][i .. i+3]
    vmulpd  (%rdi), %ymm1, %ymm2    # ymm2 = A*p        (for q)
    vaddpd  %ymm2, %ymm5, %ymm5     # accumulate into q[j]
    vmulpd  %ymm0,  %ymm1, %ymm1    # ymm1 = A*r        (for s)
    vmovupd (%rcx),  %ymm2          # ymm2 = s[i .. i+3]
    vaddpd  %ymm1,  %ymm2, %ymm2
    vmovupd %ymm2,  (%rcx)          # s[i .. i+3] += A*r
    add   $32, %rdx
    add   $32, %rcx
    add   $32, %rdi
    dec   %rax
    jnz   .Lfull

.Ltail:
    test  %r11, %r11                # m & 3 == 0 ?
    jz    .Lqstore
    vmaskmovpd (%rdx), %ymm4, %ymm1 # masked load A tail (inactive lanes = 0)
    vmaskmovpd (%rdi), %ymm4, %ymm2 # masked load p tail
    vmulpd  %ymm1, %ymm2, %ymm6     # A*p tail
    vaddpd  %ymm6, %ymm5, %ymm5     # accumulate into q[j]
    vmulpd  %ymm0, %ymm1, %ymm1     # A*r tail
    vmaskmovpd (%rcx), %ymm4, %ymm2 # masked load s tail
    vaddpd  %ymm1, %ymm2, %ymm2
    vmaskmovpd %ymm2, %ymm4, (%rcx) # masked store s tail

.Lqstore:
    # horizontal sum of ymm5 -> q[j]
    vextractf128 $1, %ymm5, %xmm1   # xmm1 = [p2, p3]
    vaddpd  %xmm1, %xmm5, %xmm1     # xmm1 = [p0+p2, p1+p3]... (elementwise)
    vhaddpd %xmm1, %xmm1, %xmm1     # total sum in low lane
    vmovsd  %xmm1, (%r8)
    add   $8, %r8

    # advance A cursor to the next row:
    # we are already past the full groups; move past the tail elements
    lea   (%rdx,%r11,8), %rdx
    inc   %r10
    jmp   .Lrow

.Ldone:
    add   $32, %rsp
    vzeroupper
    pop   %r15
    pop   %r14
    pop   %r13
    pop   %r12
    pop   %rbx
    pop   %rbp
    ret

    .size bicg, .-bicg

    .section .note.GNU-stack,"",@progbits
