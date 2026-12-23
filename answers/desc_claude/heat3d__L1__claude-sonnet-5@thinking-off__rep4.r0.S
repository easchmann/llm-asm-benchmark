# void heat3d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Repeats tsteps times: B <- stencil(A); A <- stencil(B).
# Only interior points (1..n-2 in each dim) are updated.
#
# No other functions are called. A single internal sweep routine is
# reused (via call/ret within this same translation unit) for both
# A->B and B->A passes.

    .text
    .globl heat3d
    .type heat3d, @function

heat3d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $3, %rsi
    jl      .Ldone
    test    %rdi, %rdi
    jle     .Ldone

    # Reserved for the whole function:
    #   r8  = n
    #   r9  = tsteps remaining
    #   r10 = "A" pointer (role A)
    #   r11 = "B" pointer (role B)
    mov     %rsi, %r8
    mov     %rdi, %r9
    mov     %rdx, %r10
    mov     %rcx, %r11

.Lstep_loop:
    mov     %r10, %rdx          # src = A
    mov     %r11, %rcx          # dst = B
    call    .Lsweep

    mov     %r11, %rdx          # src = B
    mov     %r10, %rcx          # dst = A
    call    .Lsweep

    dec     %r9
    jnz     .Lstep_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# -------------------------------------------------------------------------
# .Lsweep: dst[i][j][k] = src[i][j][k]
#              + 0.125*(src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k])
#              + 0.125*(src[i][j+1][k] - 2*src[i][j][k] + src[i][j-1][k])
#              + 0.125*(src[i][j][k+1] - 2*src[i][j][k] + src[i][j][k-1])
#          for interior (i,j,k) in [1, n-2]^3.
#
# Internal calling convention (NOT SysV, just for calls from heat3d body):
#   in:  rdx = src pointer, rcx = dst pointer
#   must preserve across the call: r8 (n), r9 (tsteps), r10 (A), r11 (B)
#   may clobber: rax, rbx, rbp, r12, r13, r14, r15, rsi, rdi,
#                xmm/ymm registers
# -------------------------------------------------------------------------
.Lsweep:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rsi
    push    %rdi
    # (rdx, rcx not pushed; they are our src/dst for the whole sweep)

    mov     %r8, %rbx
    imul    %rbx, %rbx          # rbx = n*n   (i-stride, elements)
    mov     %r8, %rbp           # rbp = n     (j-stride, elements)

    vmovapd .Lc125(%rip), %ymm15   # ymm15 = {0.125 x4}  broadcast constant
    vmovsd  .Lc125(%rip), %xmm14   # scalar 0.125 for remainder loop
    vmovapd .Lc2(%rip), %ymm13     # ymm13 = {2.0 x4}
    vmovsd  .Lc2(%rip), %xmm12     # scalar 2.0

    mov     $1, %r12             # r12 = i
.Li_loop:
    mov     %r8, %rax
    sub     $2, %rax             # n-2
    cmp     %rax, %r12
    jg      .Li_done

    mov     $1, %r13             # r13 = j
.Lj_loop:
    mov     %r8, %rax
    sub     $2, %rax
    cmp     %rax, %r13
    jg      .Lj_done

    # base = (i*n + j)*n   -- index of (i,j,0)
    mov     %r12, %r14
    imul    %rbp, %r14
    add     %r13, %r14
    imul    %rbp, %r14           # r14 = base index

    mov     $1, %r15             # r15 = k
    mov     %r8, %rsi
    sub     $2, %rsi             # rsi = n-2 (last valid k)

.Lk_vec_loop:
    # need k, k+1, k+2, k+3 all <= n-2, i.e. k+3 <= rsi
    mov     %r15, %rax
    add     $3, %rax
    cmp     %rsi, %rax
    jg      .Lk_scalar_loop

    lea     (%r14,%r15), %rdi    # rdi = idx(i,j,k) = base + k

    # center
    vmovupd (%rdx,%rdi,8), %ymm0          # center = src[idx..idx+3]

    # i+1 / i-1  (offset by rbx = n*n elements)
    mov     %rdi, %rax
    add     %rbx, %rax
    vmovupd (%rdx,%rax,8), %ymm1          # ip
    mov     %rdi, %rax
    sub     %rbx, %rax
    vmovupd (%rdx,%rax,8), %ymm2          # im

    # j+1 / j-1  (offset by rbp = n elements)
    mov     %rdi, %rax
    add     %rbp, %rax
    vmovupd (%rdx,%rax,8), %ymm3          # jp
    mov     %rdi, %rax
    sub     %rbp, %rax
    vmovupd (%rdx,%rax,8), %ymm4          # jm

    # k+1 / k-1 (offset by 1 element) -- unaligned loads, fine since not using aligned insn
    mov     %rdi, %rax
    inc     %rax
    vmovupd (%rdx,%rax,8), %ymm5          # kp
    mov     %rdi, %rax
    dec     %rax
    vmovupd (%rdx,%rax,8), %ymm6          # km

    # result = center + 0.125*(ip - 2*center + im)
    #                 + 0.125*(jp - 2*center + jm)
    #                 + 0.125*(kp - 2*center + km)
    vmulpd  %ymm13, %ymm0, %ymm7          # ymm7 = 2*center
    vaddpd  %ymm1, %ymm2, %ymm8           # ymm8 = ip+im
    vsubpd  %ymm7, %ymm8, %ymm8           # ymm8 = ip+im-2*center
    vaddpd  %ymm3, %ymm4, %ymm9           # ymm9 = jp+jm
    vsubpd  %ymm7, %ymm9, %ymm9           # ymm9 = jp+jm-2*center
    vaddpd  %ymm5, %ymm6, %ymm10          # ymm10 = kp+km
    vsubpd  %ymm7, %ymm10, %ymm10         # ymm10 = kp+km-2*center

    vaddpd  %ymm9, %ymm8, %ymm8           # sum of i-term + j-term
    vaddpd  %ymm10, %ymm8, %ymm8          # + k-term
    vmulpd  %ymm15, %ymm8, %ymm8          # * 0.125
    vaddpd  %ymm0, %ymm8, %ymm8           # + center

    vmovupd %ymm8, (%rcx,%rdi,8)

    add     $4, %r15
    jmp     .Lk_vec_loop

.Lk_scalar_loop:
    cmp     %rsi, %r15
    jg      .Lk_done

    lea     (%r14,%r15), %rdi

    vmovsd  (%rdx,%rdi,8), %xmm0           # center

    mov     %rdi, %rax
    add     %rbx, %rax
    vmovsd  (%rdx,%rax,8), %xmm1           # ip
    mov     %rdi, %rax
    sub     %rbx, %rax
    vmovsd  (%rdx,%rax,8), %xmm2           # im

    mov     %rdi, %rax
    add     %rbp, %rax
    vmovsd  (%rdx,%rax,8), %xmm3           # jp
    mov     %rdi, %rax
    sub     %rbp, %rax
    vmovsd  (%rdx,%rax,8), %xmm4           # jm

    mov     %rdi, %rax
    inc     %rax
    vmovsd  (%rdx,%rax,8), %xmm5           # kp
    mov     %rdi, %rax
    dec     %rax
    vmovsd  (%rdx,%rax,8), %xmm6           # km

    vmulsd  %xmm12, %xmm0, %xmm7           # 2*center
    vaddsd  %xmm1, %xmm2, %xmm8
    vsubsd  %xmm7, %xmm8, %xmm8
    vaddsd  %xmm3, %xmm4, %xmm9
    vsubsd  %xmm7, %xmm9, %xmm9
    vaddsd  %xmm5, %xmm6, %xmm10
    vsubsd  %xmm7, %xmm10, %xmm10

    vaddsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm10, %xmm8, %xmm8
    vmulsd  %xmm14, %xmm8, %xmm8
    vaddsd  %xmm0, %xmm8, %xmm8

    vmovsd  %xmm8, (%rcx,%rdi,8)

    inc     %r15
    jmp     .Lk_scalar_loop

.Lk_done:
    inc     %r13
    jmp     .Lj_loop
.Lj_done:
    inc     %r12
    jmp     .Li_loop
.Li_done:

    pop     %rdi
    pop     %rsi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .section .rodata
    .align 32
.Lc125:
    .quad   0x3FC0000000000000      # 0.125
    .quad   0x3FC0000000000000
    .quad   0x3FC0000000000000
    .quad   0x3FC0000000000000
    .align 32
.Lc2:
    .quad   0x4000000000000000      # 2.0
    .quad   0x4000000000000000
    .quad   0x4000000000000000
    .quad   0x4000000000000000
