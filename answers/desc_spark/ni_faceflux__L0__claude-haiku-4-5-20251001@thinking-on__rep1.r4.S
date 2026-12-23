.data
.align 8
const_0: .double 0.0
const_1: .double 1.0
const_half: .double 0.5

.text
.globl ni_faceflux

ni_faceflux:
    push %rbp
    mov %rsp, %rbp
    sub $1024, %rsp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    
    # Arguments: rdi=n, rsi=q, rdx=shock, rcx=hybrid,
    # xmm0=tiny, xmm1=smalldens, xmm2=smallpres, xmm3=cvisc, r8=flux
    
    mov %rdi, %r12          # r12 = n
    mov %rsi, %r13          # r13 = q
    mov %rdx, %r14          # r14 = shock
    mov %rcx, %r15b         # r15b = hybrid
    mov %r8, %rbx           # rbx = flux
    
    movsd %xmm0, -8(%rbp)   # tiny
    movsd %xmm1, -16(%rbp)  # smalldens
    movsd %xmm2, -24(%rbp)  # smallpres
    movsd %xmm3, -32(%rbp)  # cvisc
    
    mov $-1, %r10           # c = -1
    
main_loop:
    cmp %r12, %r10
    jg end_main_loop
    
    # reconstruct(q, c, f, smalldens, smallpres, qm, qp)
    # Simplified: copy Q(c) to qm and qp with clamping
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax          # rax -> Q(c, 0)
    
    lea -104(%rbp), %rdi    # qm
    lea -168(%rbp), %rsi    # qp
    
    xor %r9, %r9
copy_qm_qp:
    cmp $7, %r9
    jge clamp_qm
    movsd (%rax,%r9,8), %xmm0
    movsd %xmm0, (%rdi,%r9,8)
    movsd %xmm0, (%rsi,%r9,8)
    inc %r9
    jmp copy_qm_qp
    
clamp_qm:
    movsd (%rdi), %xmm0     # qm[DENS]
    movsd -16(%rbp), %xmm1  # smalldens
    comisd %xmm1, %xmm0
    jae clamp_qm_pres
    movsd %xmm1, (%rdi)
    
clamp_qm_pres:
    movsd 32(%rdi), %xmm0   # qm[PRES] at offset 32
    movsd -24(%rbp), %xmm1  # smallpres
    comisd %xmm1, %xmm0
    jae clamp_qp_dens
    movsd %xmm1, 32(%rdi)
    
clamp_qp_dens:
    movsd (%rsi), %xmm0     # qp[DENS]
    movsd -16(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae clamp_qp_pres
    movsd %xmm1, (%rsi)
    
clamp_qp_pres:
    movsd 32(%rsi), %xmm0   # qp[PRES]
    movsd -24(%rbp), %xmm1
    comisd %xmm1, %xmm0
    jae check_c_ge_0
    movsd %xmm1, 32(%rsi)
    
check_c_ge_0:
    cmp $0, %r10
    jl copy_prevp_final
    
    # Compute hll flag
    xor %r9d, %r9d
    test %r15b, %r15b
    jz call_riemann
    mov (%r14,%r10,8), %r9d
    test %r9d, %r9d
    jnz call_riemann
    mov 8(%r14,%r10,8), %r9d
    test %r9d, %r9d
    jz call_riemann
    mov $1, %r9d
    
call_riemann:
    lea -40(%rbp), %rdi     # prevp
    lea -104(%rbp), %rsi    # qm
    mov %r9d, %edx          # hll flag
    movsd -8(%rbp), %xmm0   # tiny
    mov %r10, %rax
    imul $5, %rax
    lea (%rbx,%rax,8), %rcx # &flux[5*c]
    
    call riemann_inline
    
    # Check for viscous flux
    movsd -32(%rbp), %xmm0  # cvisc
    movsd const_0(%rip), %xmm1
    comisd %xmm1, %xmm0
    je copy_prevp_final
    
    # a = &Q(c-1, 0), b = &Q(c, 0)
    mov %r10, %rax
    add $2, %rax
    imul $56, %rax
    add %r13, %rax          # a pointer
    mov %rax, %rdi
    
    mov %r10, %rax
    add $3, %rax
    imul $56, %rax
    add %r13, %rax          # b pointer
    mov %rax, %rsi
    
    # d = a[VELX] - b[VELX]
    movsd 8(%rdi), %xmm1
    subsd 8(%rsi), %xmm1
    
    # nu = cvisc * max(d, 0)
    movsd const_0(%rip), %xmm2
    comisd %xmm2, %xmm1
    jbe nu_is_zero
    movsd -32(%rbp), %xmm0
    mulsd %xmm0, %xmm1
    jmp nu_computed
nu_is_zero:
    movsd const_0(%rip), %xmm1
nu_computed:
    
    # cons(a, ua) - store at -472(%rbp)
    movsd (%rdi), %xmm0
    movsd %xmm0, -472(%rbp)
    movsd 8(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -464(%rbp)
    movsd 16(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -456(%rbp)
    movsd 24(%rdi), %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -448(%rbp)
    
    movsd 8(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rdi), %xmm3
    mulsd %xmm3, %xmm3
    movsd 24(%rdi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm2
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm2
    movsd 48(%rdi), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -440(%rbp)
    
    # cons(b, ub) - store at -520(%rbp)
    movsd (%rsi), %xmm0
    movsd %xmm0, -520(%rbp)
    movsd 8(%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -512(%rbp)
    movsd 16(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -504(%rbp)
    movsd 24(%rsi), %xmm4
    mulsd %xmm0, %xmm4
    movsd %xmm4, -496(%rbp)
    
    movsd 8(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 16(%rsi), %xmm3
    mulsd %xmm3, %xmm3
    movsd 24(%rsi), %xmm4
    mulsd %xmm4, %xmm4
    addsd %xmm3, %xmm2
    addsd %xmm4, %xmm2
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm2
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm2
    movsd 48(%rsi), %xmm3
    addsd %xmm3, %xmm2
    movsd %xmm2, -488(%rbp)
    
    # Apply viscous correction
    mov %r10, %rax
    imul $5, %rax
    lea (%rbx,%rax,8), %rcx # &flux[5*c]
    
    xor %r8d, %r8d
vis_loop:
    cmp $5, %r8d
    jge copy_prevp_final
    
    movsd -472(%rbp,%r8,8), %xmm0
    subsd -520(%rbp,%r8,8), %xmm0
    mulsd %xmm1, %xmm0
    movsd (%rcx,%r8,8), %xmm2
    addsd %xmm0, %xmm2
    movsd %xmm2, (%rcx,%r8,8)
    
    inc %r8d
    jmp vis_loop
    
copy_prevp_final:
    lea -168(%rbp), %rsi    # qp
    lea -40(%rbp), %rdi     # prevp
    xor %r9, %r9
copy_prevp_loop:
    cmp $7, %r9
    jge end_copy_prevp
    movsd (%rsi,%r9,8), %xmm0
    movsd %xmm0, (%rdi,%r9,8)
    inc %r9
    jmp copy_prevp_loop
    
end_copy_prevp:
    inc %r10
    jmp main_loop
    
end_main_loop:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    mov %rbp, %rsp
    pop %rbp
    ret

# Inline riemann solver
# rdi = L, rsi = R, edx = hll, xmm0 = tiny, rcx = F
riemann_inline:
    push %rbp
    mov %rsp, %rbp
    sub $320, %rsp
    
    # Save parameters
    mov %rdi, -8(%rbp)      # L
    mov %rsi, -16(%rbp)     # R
    mov %edx, -20(%rbp)     # hll
    movsd %xmm0, -28(%rbp)  # tiny
    
    # Find minimum of densities and pressures
    movsd (%rdi), %xmm1     # L[DENS]
    movsd (%rsi), %xmm2     # R[DENS]
    comisd %xmm2, %xmm1
    jbe use_r_dens
    movsd %xmm2, %xmm1
use_r_dens:
    
    movsd 32(%rdi), %xmm2   # L[PRES]
    comisd %xmm2, %xmm1
    jbe use_l_pres
    movsd %xmm2, %xmm1
use_l_pres:
    
    movsd 32(%rsi), %xmm2   # R[PRES]
    comisd %xmm2, %xmm1
    jbe use_r_pres
    movsd %xmm2, %xmm1
use_r_pres:
    
    movsd -28(%rbp), %xmm0  # tiny
    comisd %xmm0, %xmm1
    jae compute_waves
    
    # Return zero flux
    pxor %xmm0, %xmm0
    xor %r8d, %r8d
zero_loop:
    cmp $5, %r8d
    jge riemann_done
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8d
    jmp zero_loop
    
compute_waves:
    mov -8(%rbp), %rdi      # L
    mov -16(%rbp), %rsi     # R
    
    # Sound speeds
    movsd 40(%rdi), %xmm1   # L[GAMC]
    movsd 32(%rdi), %xmm2   # L[PRES]
    mulsd %xmm1, %xmm2
    movsd (%rdi), %xmm1
    divsd %xmm1, %xmm2
    sqrtsd %xmm2, %xmm6     # al
    
    movsd 40(%rsi), %xmm1   # R[GAMC]
    movsd 32(%rsi), %xmm3   # R[PRES]
    mulsd %xmm1, %xmm3
    movsd (%rsi), %xmm1
    divsd %xmm1, %xmm3
    sqrtsd %xmm3, %xmm7     # ar
    
    # sl = min(L[VELX] - al, R[VELX] - ar)
    movsd 8(%rdi), %xmm1
    subsd %xmm6, %xmm1
    movsd 8(%rsi), %xmm2
    subsd %xmm7, %xmm2
    comisd %xmm2, %xmm1
    jbe use_l_sl
    movsd %xmm2, %xmm1
use_l_sl:
    movsd %xmm1, %xmm4      # sl
    
    # sr = max(L[VELX] + al, R[VELX] + ar)
    movsd 8(%rdi), %xmm1
    addsd %xmm6, %xmm1
    movsd 8(%rsi), %xmm2
    addsd %xmm7, %xmm2
    comisd %xmm2, %xmm1
    jae use_l_sr
    movsd %xmm2, %xmm1
use_l_sr:
    movsd %xmm1, %xmm5      # sr
    
    # cons(L, ul) at -40(%rbp)
    movsd (%rdi), %xmm0
    movsd %xmm0, -40(%rbp)
    movsd 8(%rdi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -32(%rbp)
    movsd 16(%rdi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -24(%rbp)
    movsd 24(%rdi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -16(%rbp)
    
    movsd 8(%rdi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rdi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 24(%rdi), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%rdi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -8(%rbp)
    
    # cons(R, ur) at -80(%rbp)
    movsd (%rsi), %xmm0
    movsd %xmm0, -80(%rbp)
    movsd 8(%rsi), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -72(%rbp)
    movsd 16(%rsi), %xmm2
    mulsd %xmm0, %xmm2
    movsd %xmm2, -64(%rbp)
    movsd 24(%rsi), %xmm3
    mulsd %xmm0, %xmm3
    movsd %xmm3, -56(%rbp)
    
    movsd 8(%rsi), %xmm1
    mulsd %xmm1, %xmm1
    movsd 16(%rsi), %xmm2
    mulsd %xmm2, %xmm2
    movsd 24(%rsi), %xmm3
    mulsd %xmm3, %xmm3
    addsd %xmm2, %xmm1
    addsd %xmm3, %xmm1
    movsd const_half(%rip), %xmm0
    mulsd %xmm0, %xmm1
    movsd (%rsi), %xmm0
    mulsd %xmm0, %xmm1
    movsd 48(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -48(%rbp)
    
    # phys(L, ul, fl) at -120(%rbp)
    movsd 8(%rdi), %xmm0    # L[VELX]
    movsd -40(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -120(%rbp)
    
    movsd -32(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -112(%rbp)
    
    movsd -24(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -104(%rbp)
    
    movsd -16(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -96(%rbp)
    
    movsd -8(%rbp), %xmm1
    movsd 32(%rdi), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -88(%rbp)
    
    # phys(R, ur, fr) at -160(%rbp)
    movsd 8(%rsi), %xmm0    # R[VELX]
    movsd -80(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -160(%rbp)
    
    movsd -72(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    movsd %xmm1, -152(%rbp)
    
    movsd -64(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -144(%rbp)
    
    movsd -56(%rbp), %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -136(%rbp)
    
    movsd -48(%rbp), %xmm1
    movsd 32(%rsi), %xmm2
    addsd %xmm2, %xmm1
    mulsd %xmm0, %xmm1
    movsd %xmm1, -128(%rbp)
    
    # HLL flux
    movsd const_0(%rip), %xmm0
    comisd %xmm0, %xmm4     # sl >= 0?
    jbe check_sr_negative
    
    # sl > 0: use left flux
    xor %r8d, %r8d
copy_fl:
    cmp $5, %r8d
    jge riemann_done
    movsd -120(%rbp,%r8,8), %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8d
    jmp copy_fl
    
check_sr_negative:
    movsd const_0(%rip), %xmm0
    comisd %xmm0, %xmm5     # sr < 0?
    jae hll_average
    
    # sr < 0: use right flux
    xor %r8d, %r8d
copy_fr:
    cmp $5, %r8d
    jge riemann_done
    movsd -160(%rbp,%r8,8), %xmm0
    movsd %xmm0, (%rcx,%r8,8)
    inc %r8d
    jmp copy_fr
    
hll_average:
    # HLL average: (sr*fl - sl*fr + sr*sl*(ur - ul))/(sr - sl)
    movsd %xmm5, %xmm0
    subsd %xmm4, %xmm0
    movsd %xmm0, -200(%rbp)  # sr - sl
    
    xor %r8d, %r8d
hll_loop:
    cmp $5, %r8d
    jge riemann_done
    
    movsd -120(%rbp,%r8,8), %xmm0   # fl[v]
    mulsd %xmm5, %xmm0              # sr * fl[v]
    
    movsd -160(%rbp,%r8,8), %xmm1   # fr[v]
    mulsd %xmm4, %xmm1              # sl * fr[v]
    subsd %xmm1, %xmm0              # sr*fl - sl*fr
    
    movsd -80(%rbp,%r8,8), %xmm1    # ur[v]
    subsd -40(%rbp,%r8,8), %xmm1    # ur[v] - ul[v]
    
    movsd %xmm5, %xmm2
    mulsd %xmm4, %xmm2              # sr * sl
    mulsd %xmm1, %xmm2
    addsd %xmm2, %xmm0
    
    movsd -200(%rbp), %xmm1         # sr - sl
    divsd %xmm1, %xmm0
    
    movsd %xmm0, (%rcx,%r8,8)
    
    inc %r8d
    jmp hll_loop
    
riemann_done:
    mov %rbp, %rsp
    pop %rbp
    ret
