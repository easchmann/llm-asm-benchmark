# ============================================================================
# heat3d.S — 3D heat-equation stencil kernel
# GNU assembler (GAS), AT&T syntax, x86-64 Linux, System V ABI.
#
# void heat3d(long tsteps, long n, double *A, double *B)
#
#   A and B are n x n x n arrays, element (i,j,k) at index (i*n + j)*n + k.
#   Repeated tsteps times:
#       B[i,j,k] = A[i,j,k] + 0.125*D_i + 0.125*D_j + 0.125*D_k
#         D_i = A[i+1,j,k] - 2*A[i,j,k] + A[i-1,j,k]
#         D_j = A[i,j+1,k] - 2*A[i,j,k] + A[i,j-1,k]
#         D_k = A[i,j,k+1] - 2*A[i,j,k] + A[i,j,k-1]
#       for all 1 <= i,j,k <= n-2 (boundary elements of A and B untouched),
#       then the same stencil from B back into A.
#
# Uses AVX (VEX-encoded, 256-bit) for the inner k loop, 4 doubles per
# iteration, plus a VEX scalar (SSE2-equivalent) tail. Requires AVX.
# ============================================================================

    .text
    .globl heat3d
    .type  heat3d, @function

# ----------------------------------------------------------------------------
# Register plan
#   rbx  : A (survives the internal stencil calls)
#   r12  : B (survives the internal stencil calls)
#   r13  : src array base   (argument to .Lstencil)
#   r14  : dst array base   (argument to .Lstencil)
#   r15  : row stride in bytes = 8*n
#   r8   : i loop counter        (1 .. m)
#   r9   : j loop counter        (1 .. m)
#   r10  : inner-loop counter    (vector groups / scalar tail count)
#   r11  : k byte offset (first element of the group) / scratch
#   rax  : center row pointer (C)          rdx : destination row pointer
#   rsi  : (i,j-1,k) row pointer           rdi : (i,j+1,k) row pointer
#   rcx  : (i-1,j,k) plane pointer         rbp : (i+1,j,k) plane pointer
#
# Stack frame (offsets shown as seen inside .Lstencil, i.e. after the
# internal `call` has pushed its return address):
#   16(%rsp) : n        (also 8(%rsp) as seen from heat3d level)
#   24(%rsp) : m = n-2  (scratch, saved per stencil call)
#    8(%rsp) : tsteps remaining (as seen from .Lstencil)
#    0(%rsp) : tsteps remaining (as seen from heat3d level)
#
# ymm4 = 0.125 broadcast constant, ymm0/1/2/3/5 scratch.
# ----------------------------------------------------------------------------

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15
    sub  $32, %rsp                  # local slots: [rsp]=tsteps, [rsp+8]=n,
                                    # [rsp+16]/[rsp+24] scratch
    mov  %rdi, (%rsp)               # tsteps remaining counter
    mov  %rsi, 8(%rsp)              # n
    mov  %rdx, %rbx                 # rbx = A
    mov  %rcx, %r12                 # r12 = B
.Ltstep:
    mov  %rbx, %r13                 # src = A
    mov  %r12, %r14                 # dst = B
    call .Lstencil                  # B = stencil(A)
    mov  %r12, %r13                 # src = B
    mov  %rbx, %r14                 # dst = A
    call .Lstencil                  # A = stencil(B)
    decq (%rsp)                     # one time step done
    jnz  .Ltstep
    vzeroupper                      # clear upper ymm state for our caller
    add  $32, %rsp
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
.Lsize_heat3d:
    .size heat3d, .Lsize_heat3d - heat3d

# ----------------------------------------------------------------------------
# .Lstencil: one full sweep  dst = stencil(src)
#   inputs : %r13 = src base, %r14 = dst base, n at 16(%rsp)
#   clobbers: rax,rcx,rdx,rsi,rdi,rbp,r8-r15 and all xmm/ymm
#   preserves: rbx, r12 (and rsp, of course)
# ----------------------------------------------------------------------------
.Lstencil:
    mov  16(%rsp), %rsi             # n
    lea  -2(%rsi), %r10             # m = n - 2  (interior count per axis)
    mov  %r10, 24(%rsp)             # save m
    mov  %rsi, %r15
    shl  $3, %r15                   # r15 = row stride in bytes = 8*n
    vbroadcastsd .LConstant(%rip), %ymm4   # ymm4/xmm4 = 0.125

    mov  $1, %r8                    # i = 1
.Liloop:
    # -- center row pointer at (i, 1), dst row pointer likewise --------------
    mov  %r8, %rax
    imul 16(%rsp), %rax             # i * n
    imul %r15, %rax                 # i * n * (8*n) bytes = i * plane
    add  %r15, %rax                 # + one row (j = 1)
    add  %r13, %rax                 # + src  -> center row pointer C
    mov  %r8, %rdx
    imul 16(%rsp), %rdx             # i * n
    imul %r15, %rdx                 # i * plane bytes
    add  %r15, %rdx
    add  %r14, %rdx                 # dst row pointer
    mov  $1, %r9                    # j = 1
.Ljloop:
    mov  %rax, %rsi
    sub  %r15, %rsi                 # row (i, j-1)   : Jm
    mov  %rax, %rdi
    add  %r15, %rdi                 # row (i, j+1)   : Jp
    mov  16(%rsp), %r11
    imul %r15, %r11                 # plane stride bytes = n * rowstride
    mov  %rax, %rcx
    sub  %r11, %rcx                 # plane (i-1, j) : Im
    mov  %rax, %rbp
    add  %r11, %rbp                 # plane (i+1, j) : Ip

    mov  $8, %r11                   # k byte offset: interior k starts at 1
    mov  24(%rsp), %r10
    shr  $2, %r10                   # number of 4-wide vector groups
    test %r10, %r10
    jz   .Lscala
.Lkvec:                             # --- AVX: 4 k-values per iteration ------
    vmovupd (%rax,%r11), %ymm0      # C       = A[i,j, k .. k+3]
    vaddpd  %ymm0, %ymm0, %ymm5     # 2C
    vmovupd -8(%rax,%r11), %ymm1    # A[i,j,k-1 .. k+2]
    vmovupd 8(%rax,%r11), %ymm2     # A[i,j,k+1 .. k+4]
    vsubpd  %ymm5, %ymm2, %ymm2     # k-axis next - 2C
    vaddpd  %ymm1, %ymm2, %ymm2     # (next - 2C) + prev
    vmulpd  %ymm4, %ymm2, %ymm2     # * 0.125
    vaddpd  %ymm2, %ymm0, %ymm3     # acc = C + 0.125*D_k
    vmovupd (%rsi,%r11), %ymm1      # A[i,j-1,k ..]
    vsubpd  %ymm5, %ymm1, %ymm1     # j-axis prev - 2C
    vaddpd  (%rdi,%r11), %ymm1, %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1     # * 0.125
    vaddpd  %ymm1, %ymm3, %ymm3     # acc += 0.125*D_j
    vmovupd (%rcx,%r11), %ymm1      # A[i-1,j,k ..]
    vsubpd  %ymm5, %ymm1, %ymm1     # i-axis prev - 2C
    vaddpd  (%rbp,%r11), %ymm1, %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1     # * 0.125
    vaddpd  %ymm1, %ymm3, %ymm3     # acc += 0.125*D_i
    vmovupd %ymm3, (%rdx,%r11)      # B[i,j, k .. k+3]
    add  $32, %r11                  # next group of 4
    dec  %r10
    jnz  .Lkvec
.Lscala:                            # --- scalar tail: k = 4g+1 .. m ---------
    mov  24(%rsp), %r10
    and  $3, %r10                   # remaining interior k values
    test %r10, %r10
    jz   .Lkdone
.Lksc:
    vmovsd  (%rax,%r11), %xmm0      # C
    vaddsd  %xmm0, %xmm0, %xmm5     # 2C
    vmovsd  8(%rax,%r11), %xmm1     # next in k
    vsubsd  %xmm5, %xmm1, %xmm1     # next - 2C
    vaddsd  -8(%rax,%r11), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1     # 0.125 * D_k
    vaddsd  %xmm1, %xmm0, %xmm3     # acc = C + 0.125*D_k
    vmovsd  (%rsi,%r11), %xmm1      # j-1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rdi,%r11), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1     # 0.125 * D_j
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  (%rcx,%r11), %xmm1      # i-1
    vsubsd  %xmm5, %xmm1, %xmm1
    vaddsd  (%rbp,%r11), %xmm1, %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1     # 0.125 * D_i
    vaddsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%r11)      # store B[i,j,k]
    add  $8, %r11                   # next k
    dec  %r10
    jnz  .Lksc
.Lkdone:
    add  %r15, %rax                 # C row -> next j
    add  %r15, %rdx                 # dst row -> next j
    inc  %r9                        # j++
    cmp  24(%rsp), %r9              # j <= m ?
    jle  .Ljloop
    inc  %r8                        # i++
    cmp  24(%rsp), %r8              # i <= m ?
    jle  .Liloop
    ret
.Lsize_stencil:
    .size .Lstencil, .Lsize_stencil - .Lstencil

# ----------------------------------------------------------------------------
    .section .rodata
    .align 32
.LConstant:
    .quad  0x3fc0000000000000       # 0.125

    .section .note.GNU-stack,"",@progbits
