# void gesummv(long n, double alpha, double beta,
#               const double *A, const double *B,
#               double *tmp, const double *x, double *y)
#
# Computes: tmp = A*x ; y = alpha*tmp + beta*(B*x)
#
# GNU assembler, AT&T syntax, System V AMD64, AVX/FMA (no AVX-512).
#
# Register plan (arguments on entry):
#   rdi = n      xmm0 = alpha   xmm1 = beta
#   rsi = A      rdx = B        rcx = tmp    r8 = x    r9 = y
#
# Callee-saved usage:
#   r12 = n          r13 = current row pointer
#   r15 = x          rbx = tb = (n & ~3) * 8   (covered bytes by full vectors)
#   rbp = rowsize = n * 8
#
# Stack (32 bytes):
#   [rsp+0]  = alpha      [rsp+8] = beta      [rsp+16] = n & 3 (qword)

    .text
    .globl  gesummv
    .type   gesummv, @function

# ---------------------------------------------------------------------------
# dotpass base, dst, id
#
# For each row r in [0,n): dst[r] = dot(matrix_row_ptr, x)
#   base = register holding matrix base pointer (rsi or rdx), left intact
#   dst  = register holding output vector base (rcx or r9), left intact
#   id   = numeric suffix for local labels
#
# Inner loop: two independent FMA accumulator chains over full 4-lane
# vectors; a masked AVX tail (mask depends only on n % 4, built once)
# covers the last (n & 3) elements exactly once.
# Uses: ymm0..ymm3 (data), rax, r10, r11, r13; preserves ymm4..ymm7,
# rsi, rdx, rcx, r9, r12, rbx, rbp, r15.
# ---------------------------------------------------------------------------
    .macro  dotpass base, dst, id
    mov     r13, \base                 # r13 = matrix row pointer (start)
    mov     r10, \dst                  # r10 = destination element pointer
    mov     r11, r12                   # row counter = n
.Lrow\id:
    vpxor   xmm0, xmm0, xmm0           # accumulator 0 = 0
    vpxor   xmm1, xmm1, xmm1           # accumulator 1 = 0
    xor     eax, eax                   # byte offset into row = 0
.Lvec\id:
    cmp     rax, rbx                   # offset >= tb (full-vector part done)?
    jae     .Ltail\id
    vmovupd ymm2, [r15 + rax]          # x[j..j+3]
    vfmadd231pd ymm0, ymm2, [r13 + rax]  # acc0 += x * row[j..j+3]
    add     rax, 32
    cmp     rax, rbx
    jae     .Ltail\id
    vmovupd ymm3, [r15 + rax]          # x[j..j+3]
    vfmadd231pd ymm1, ymm3, [r13 + rax]  # acc1 += x * row[j..j+3]
    add     rax, 32
    jmp     .Lvec\id
.Ltail\id:
    # Masked tail: lanes l < (n & 3) load row[end + l] and x[end + l]
    # (end = tb/8; these are exactly the uncovered elements). Masked-off
    # lanes are zeroed and never access memory, so this is safe even when
    # (n & 3) == 0 (mask all zero, loads/stores touch nothing).
    vmaskmovpd ymm2, ymm6, [r15 + rax] # masked x tail
    vmaskmovpd ymm3, ymm6, [r13 + rax] # masked row tail
    vfmadd231pd ymm0, ymm3, ymm2       # acc0 += masked_x * masked_row
    vaddpd   ymm0, ymm0, ymm1          # combine the two chains
    vhaddpd  ymm0, ymm0, ymm0          # [a0+a1, a2+a3, a0+a1, a2+a3]
    vhaddpd  ymm0, ymm0, ymm0          # [sum, sum, sum, sum]
    vmovsd  [r10], xmm0                # dst[i] = dot product
    add     r10, 8
    add     r13, rbp                   # advance to next matrix row
    dec     r11
    jnz     .Lrow\id
    .endm

# ---------------------------------------------------------------------------
gesummv:
    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r15
    sub     rsp, 32

    vmovsd  [rsp], xmm0                # save alpha
    vmovsd  [rsp+8], xmm1              # save beta
    mov     r12, rdi                   # r12 = n
    mov     r15, r8                    # r15 = x

    mov     rbp, rdi                   # rowsize = n * 8 bytes
    shl     rbp, 3

    mov     rbx, rdi                   # tb = (n & ~3) * 8 == (n*8) & ~31
    shl     rbx, 3
    and     rbx, -32

    mov     rax, rdi                   # tail element count = n & 3
    and     rax, 3
    mov     [rsp+16], rax
    vpbroadcastq ymm7, [rsp+16]        # broadcast tail count
    # Build dword/qword mask: lane l enabled iff l < (n & 3).
    vpcmpgtq ymm6, ymm7, .Lidx(%rip)   # ymm6 = (tailcount > l) per lane
                                       # all-ones qword on enabled lanes,
                                       # valid mask for vmaskmovpd

    # ---- pass 1: tmp = A * x --------------------------------------------
    dotpass rsi, rcx, 1

    # ---- pass 2: y = B * x ----------------------------------------------
    dotpass rdx, r9, 2

    # ---- pass 3: y = alpha*tmp + beta*y ----------------------------------
    vbroadcastsd ymm4, [rsp]           # ymm4 = alpha
    vbroadcastsd ymm5, [rsp+8]         # ymm5 = beta
    xor     eax, eax
.Lcvec:
    cmp     rax, rbx                   # full-vector part
    jae     .Lctail
    vmovupd ymm0, [r9 + rax]           # y chunk
    vmulpd  ymm0, ymm0, ymm5           # beta * y
    vfmadd231pd ymm0, ymm4, [rcx + rax]  # += alpha * tmp
    vmovupd [r9 + rax], ymm0
    add     rax, 32
    jmp     .Lcvec
.Lctail:
    vmaskmovpd ymm1, ymm6, [r9 + rax]  # masked y tail
    vmulpd  ymm1, ymm1, ymm5           # beta * y
    vmaskmovpd ymm2, ymm6, [rcx + rax] # masked tmp tail
    vfmadd231pd ymm1, ymm4, ymm2       # += alpha * tmp
    vmaskmovpd [r9 + rax], ymm6, ymm1  # masked store back into y

    vzeroupper
    add     rsp, 32
    pop     r15
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

# ---------------------------------------------------------------------------
# Constant: lane indices 0,1,2,3 (used to build the tail mask)
# ---------------------------------------------------------------------------
    .section .rodata
    .align 32
.Lidx:
    .quad 0, 1, 2, 3

    .section .note.GNU-stack,"",@progbits
