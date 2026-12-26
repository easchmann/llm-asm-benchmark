.text
.globl cg
.type cg,@function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#
# Stack layout (locals), after prologue, at fixed offsets from %rbp (our own frame pointer):
#   We use %rbp as frame base for locals (classic frame pointer), saving caller's args
#   into the local area so we have free use of all other GPRs.
#
# Local slots (relative to %rbp):
#   -8   : nx
#   -16  : ny
#   -24  : nz
#   -32  : iters
#   -40  : b pointer
#   -48  : x pointer
#   -56  : r_vec pointer (work + 0)
#   -64  : p_vec pointer (work + n)
#   -72  : Ap_vec pointer (work + 2n)
#   -80  : n   (nx*ny*nz)
#   -88  : sy  (ny*nz)  stride for i
#   -96  : sz  (nz)     stride for j
#   -104 : rr  (r.r)            as double, stored via movsd
#   -112 : alpha (double)
#   -120 : beta  (double)
#   -128 : tmp double
#   -136 : loop index m (iters counter)  -- use integer, but keep 8 bytes
#
# Total local frame size: 144 bytes (round to 160 for alignment safety)

cg:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $160, %rsp

    # Save incoming args (note: %rbp now is frame base, old %rbp value already pushed;
    # arguments came in via rdi,rsi,rdx,rcx,r8,r9, and work via stack at
    # [original_rsp + 8] = [%rbp + 16] since we pushed old rbp (8 bytes) then return
    # addr is below that: layout at entry to function (before push %rbp):
    #   [rsp0]      = return address
    #   [rsp0 + 8]  = work (7th arg)
    # After "push %rbp", rsp = rsp0 - 8, and that location holds old rbp.
    # We set %rbp = rsp (= rsp0 - 8). So [rbp] = old rbp (saved), [rbp+8] = return addr,
    # [rbp+16] = work.
    mov     16(%rbp), %r10     # work pointer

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
    # Step 1: Ap_vec (temp) = A * x0   -> we compute into Ap_vec first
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
    vxorpd  %xmm1, %xmm1, %xmm1   # accumulator for rr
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
    # xmm1 = pAp
    vmovsd  -104(%rbp), %xmm0    # rr
    vdivsd  %xmm1, %xmm0, %xmm2  # alpha = rr / pAp
    vmovsd  %xmm2, -112(%rbp)

    # x += alpha * p ; r -= alpha * Ap ; compute rr_new
    mov     -80(%rbp), %rcx      # n
    mov     -48(%rbp), %rsi      # x
    mov     -64(%rbp), %rdx      # p
    mov     -56(%rbp), %rdi      # r
    mov     -72(%rbp), %r8       # Ap
    vmovsd  -112(%rbp), %xmm3    # alpha (broadcast as scalar)
    xor     %rax, %rax
    vxorpd  %xmm1, %xmm1, %xmm1  # rr_new accumulator
update_loop:
    cmp     %rcx, %rax
    jge     update_done
    vmovsd  (%rdx,%rax,8), %xmm4   # p_i
    vmovsd  (%rsi,%rax,8), %xmm0   # x_i
    vfmadd231sd %xmm3, %xmm4, %xmm0   # x_i += alpha*p_i  (xmm0 = xmm3*xmm4+xmm0)
    vmovsd  %xmm0, (%rsi,%rax,8)

    vmovsd  (%r8,%rax,8), %xmm5    # Ap_i
    vmovsd  (%rdi,%rax,8), %xmm6   # r_i
    vfnmadd231sd %xmm3, %xmm5, %xmm6  # r_i -= alpha*Ap_i -> xmm6 = -(xmm3*xmm5)+xmm6
    vmovsd  %xmm6, (%rdi,%rax,8)

    vmulsd  %xmm6, %xmm6, %xmm7
    vaddsd  %xmm7, %xmm1, %xmm1

    inc     %rax
    jmp     update_loop
update_done:
    # xmm1 = rr_new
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
    vmovsd  (%rdx,%rax,8), %xmm4   # p_i
    vmovsd  (%rsi,%rax,8), %xmm0   # r_i
    vfmadd231sd %xmm3, %xmm4, %xmm0  # xmm0 = beta*p_i + r_i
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
# Uses: nx,ny,nz,sy,sz from frame; clobbers many regs; preserves %rbp
#############################################################################
apply_A:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rsi
    push    %rdi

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
    vmulsd  six_const(%rip), %xmm0, %xmm0    # 6 * center

    # i-1 neighbor
    cmp     $0, %r8
    je      ap_skip_im1
    mov     %rax, %rcx
    sub     %r15, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_im1:
    # i+1 neighbor
    mov     %r8, %rcx
    inc     %rcx
    cmp     %r12, %rcx
    jge     ap_skip_ip1
    mov     %rax, %rcx
    add     %r15, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_ip1:
    # j-1 neighbor
    cmp     $0, %r9
    je      ap_skip_jm1
    mov     %rax, %rcx
    sub     %rbx, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_jm1:
    # j+1 neighbor
    mov     %r9, %rcx
    inc     %rcx
    cmp     %r13, %rcx
    jge     ap_skip_jp1
    mov     %rax, %rcx
    add     %rbx, %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_jp1:
    # k-1 neighbor
    cmp     $0, %r10
    je      ap_skip_km1
    mov     %rax, %rcx
    dec     %rcx
    vsubsd  (%rsi,%rcx,8), %xmm0, %xmm0
ap_skip_km1:
    # k+1 neighbor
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

    pop     %rdi
    pop     %rsi
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.section .rodata
.align 8
six_const:
    .double 6.0
