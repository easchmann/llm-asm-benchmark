.text
.globl cg
.type cg,@function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $160, %rsp

    mov     16(%rbp), %r10     # work pointer (7th arg, from stack)

    mov     %rdi, -8(%rbp)     # nx
    mov     %rsi, -16(%rbp)    # ny
    mov     %rdx, -24(%rbp)    # nz
    mov     %rcx, -32(%rbp)    # iters
    mov     %r8,  -40(%rbp)    # b
    mov     %r9,  -48(%rbp)    # x

    # n = nx*ny*nz
    mov     %rdi, %rax
    imul    %rsi, %rax
    imul    %rdx, %rax
    mov     %rax, -80(%rbp)    # n

    # sy = ny*nz ; sz = nz
    mov     %rsi, %r11
    imul    %rdx, %r11
    mov     %r11, -88(%rbp)    # sy
    mov     %rdx, -96(%rbp)    # sz

    # r_vec = work ; p_vec = work+n ; Ap_vec = work+2n
    mov     %r10, -56(%rbp)
    lea     (%r10,%rax,8), %r11
    mov     %r11, -64(%rbp)
    lea     (%r11,%rax,8), %r11
    mov     %r11, -72(%rbp)

    #####################################################################
    # Step 1: Ap_vec (temp) = A * x0
    #####################################################################
    mov     -48(%rbp), %rsi    # src = x
    mov     -72(%rbp), %rdi    # dst = Ap_vec (temp use)
    call    apply_A

    # r_vec = b - Ap_vec ; p_vec = r_vec ; rr = r.r
    mov     -80(%rbp), %rcx    # n
    mov     -40(%rbp), %rsi    # b
    mov     -72(%rbp), %rdx    # Ap_vec (A*x0)
    mov     -56(%rbp), %rdi    # r_vec
    mov     -64(%rbp), %r8     # p_vec
    xor     %rax, %rax
    vxorpd  %xmm1, %xmm1, %xmm1
init_loop:
    cmp     %rcx, %rax
    jge     init_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vsubsd  (%rdx,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi,%rax,8)
    vmovsd  %xmm0, (%r8,%rax,8)
    vmulsd  %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    inc     %rax
    jmp     init_loop
init_done:
    vmovsd  %xmm1, -104(%rbp)    # rr = r.r

    #####################################################################
    # Main CG loop
    #####################################################################
    mov     $0, %rax
    mov     %rax, -136(%rbp)     # m = 0
main_loop:
    mov     -32(%rbp), %rcx      # iters
    mov     -136(%rbp), %rax
    cmp     %rcx, %rax
    jge     main_done

    # Ap_vec = A * p_vec
    mov     -64(%rbp), %rsi      # src = p
    mov     -72(%rbp), %rdi      # dst = Ap
    call    apply_A

    # pAp = p . Ap
    mov     -80(%rbp), %rcx      # n
    mov     -64(%rbp), %rsi      # p
    mov     -72(%rbp), %rdx      # Ap
    xor     %rax, %rax
    vxorpd  %xmm1, %xmm1, %xmm1
dot_pAp:
    cmp     %rcx, %rax
    jge     dot_pAp_done
    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    inc     %rax
    jmp     dot_pAp
dot_pAp_done:
    vmovsd  -104(%rbp), %xmm0    # rr
    vdivsd  %xmm1, %xmm0, %xmm2  # alpha = rr / pAp
    vmovsd  %xmm2, -112(%rbp)

    # x += alpha * p ; r -= alpha * Ap ; compute rr_new
    mov     -80(%rbp), %rcx      # n
    mov     -48(%rbp), %rsi      # x
    mov     -64(%rbp), %rdx      # p
    mov     -56(%rbp), %rdi      # r
    mov     -72(%rbp), %r8       # Ap
    vmovsd  -112(%rbp), %xmm3    # alpha
    xor     %rax, %rax
    vxorpd  %xmm1, %xmm1, %xmm1
update_loop:
    cmp     %rcx, %rax
    jge     update_done
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%rsi,%rax,8), %xmm0
    vfmadd231sd %xmm3, %xmm4, %xmm0
    vmovsd  %xmm0, (%rsi,%rax,8)

    vmovsd  (%r8,%rax,8), %xmm5
    vmovsd  (%rdi,%rax,8), %xmm6
    vfnmadd231sd %xmm3, %xmm5, %xmm6
    vmovsd  %xmm6, (%rdi,%rax,8)

    vmulsd  %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1

    inc     %rax
    jmp     update_loop
update_done:
    vmovsd  -104(%rbp), %xmm0    # old rr
    vdivsd  %xmm0, %xmm1, %xmm2  # beta = rr_new / rr
    vmovsd  %xmm2, -120(%rbp)
    vmovsd  %xmm1, -104(%rbp)    # rr = rr_new

    # p = r + beta * p
    mov     -80(%rbp), %rcx      # n
    mov     -56(%rbp), %rsi      # r
    mov     -64(%rbp), %rdx      # p
    vmovsd  -120(%rbp), %xmm3    # beta
    xor     %rax, %rax
p_update_loop:
    cmp     %rcx, %rax
    jge     p_update_done
    vmovsd  (%rdx,%rax,8), %xmm4
    vmovsd  (%rsi,%rax,8), %xmm0
    vfmadd231sd %xmm3, %xmm4, %xmm0
    vmovsd  %xmm0, (%rdx,%rax,8)
    inc     %rax
    jmp     p_update_loop
p_update_done:

    mov     -136(%rbp), %rax
    inc     %rax
    mov     %rax, -136(%rbp)
    jmp     main_loop

main_done:
    vmovsd  -104(%rbp), %xmm0   # return value: rr
    add     $160, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

#############################################################################
# apply_A: dst[idx] = 6*src[idx] - sum of up-to-6 neighbors (zero outside grid)
# Input: %rsi = src pointer, %rdi = dst pointer
# Reads nx,ny,nz,sy,sz from caller's frame via %rbp (cg's frame, still valid
# since apply_A is only called from cg and does not set up its own %rbp).
# Must preserve all registers not explicitly designated as scratch per
# the calling convention, i.e. rbx, rbp, r12-r15, and rsp (and rsi/rdi are
# themselves args here but apply_A is an internal helper, not a true
# SysV-ABI callee of arbitrary external code, so we still save/restore
# everything we touch to be safe).
#############################################################################
apply_A:
    push    %rsi
    push    %rdi
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     -8(%rbp), %r12    # nx
    mov     -16(%rbp), %r13   # ny
    mov     -24(%rbp), %r14   # nz
    mov     -88(%rbp), %r15   # sy = ny*nz
    mov     -96(%rbp), %rbx   # sz = nz

    xor     %r8, %r8          # i = 0
ap_i_loop:
    cmp     %r12, %r8
    jge     ap_i_done
    xor     %r9, %r9          # j = 0
ap_j_loop:
    cmp     %r13, %r9
    jge     ap_j_done
    xor     %r10, %r10        # k = 0
ap_k_loop:
    cmp     %r14, %r10
    jge     ap_k_done

    # idx = i*sy + j*sz + k
    mov     %r8, %rax
    imul    %r15, %rax
    mov     %r9, %rcx
    imul    %rbx, %rcx
    add     %rcx, %rax
    add     %r10, %rax         # %rax = idx

    vmovsd  (%rsi,%rax,8), %xmm0
    vmulsd  six_const(%rip), %xmm0, %xmm0

    cmp     $0, %r8
    je      ap_skip_im1
    mov     %rax, %rcx
    sub     %r15, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_im1:
    mov     %r8, %rcx
    inc     %rcx
    cmp     %r12, %rcx
    jge     ap_skip_ip1
    mov     %rax, %rcx
    add     %r15, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_ip1:
    cmp     $0, %r9
    je      ap_skip_jm1
    mov     %rax, %rcx
    sub     %rbx, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_jm1:
    mov     %r9, %rcx
    inc     %rcx
    cmp     %r13, %rcx
    jge     ap_skip_jp1
    mov     %rax, %rcx
    add     %rbx, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_jp1:
    cmp     $0, %r10
    je      ap_skip_km1
    mov     %rax, %rcx
    dec     %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_km1:
    mov     %r10, %rcx
    inc     %rcx
    cmp     %r14, %rcx
    jge     ap_skip_kp1
    mov     %rax, %rcx
    inc     %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_kp1:

    vmovsd  %xmm0, (%rdi,%rax,8)

    inc     %r10
    jmp     ap_k_loop
ap_k_done:
    inc     %r9
    jmp     ap_j_loop
ap_j_done:
    inc     %r8
    jmp     ap_i_loop
ap_i_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rdi
    pop     %rsi
    ret

.section .rodata
.align 8
six_const:
    .double 6.0
