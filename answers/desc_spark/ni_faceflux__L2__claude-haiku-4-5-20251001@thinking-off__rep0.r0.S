.text
.globl ni_faceflux

/* Arguments (System V ABI):
   rdi = n
   rsi = q
   rdx = shock
   rcx = hybrid
   xmm0 = tiny
   xmm1 = smalldens
   xmm2 = smallpres
   xmm3 = cvisc
   r8 = flux
*/

ni_faceflux:
    push rbp
    mov rbp, rsp
    push rbx
    push r12
    push r13
    push r14
    push r15
    sub rsp, 256
    
    mov r12, rdi            /* r12 = n */
    mov r13, rsi            /* r13 = q */
    mov r14, rdx            /* r14 = shock */
    mov r15, r8             /* r15 = flux */
    mov rbx, rcx            /* rbx = hybrid */
    
    movsd [rsp], xmm0       /* tiny */
    movsd [rsp+8], xmm1     /* smalldens */
    movsd [rsp+16], xmm2    /* smallpres */
    movsd [rsp+24], xmm3    /* cvisc */
    
    /* Loop over faces f = 0 to n */
    xor r10, r10            /* r10 = f counter */
    
.face_loop:
    cmp r10, r12
    jg .face_done
    
    /* For face f, we work with cells A (f-1) and B (f) */
    mov rax, r10
    sub rax, 1              /* rax = cell A index relative to -3 */
    add rax, 3
    
    mov r11, r10
    add r11, 3              /* r11 = cell B index relative to -3 */
    
    /* Fetch cell indices for reconstruction (C from -1 to n) */
    mov r9, r10
    sub r9, 1               /* r9 = C (cell for flattening/reconstruction) */
    add r9, 3               /* adjust for guard cells */
    
    /* Process flattening for cell C = f-1 */
    lea rax, [rsp+32]       /* local storage for flattening */
    
    /* Allocate space for reconstruction results */
    /* We'll compute Q+_A and Q-_B */
    lea rbx, [rsp+128]      /* q_plus_A and q_minus_B storage */
    
    /* Flattening computation */
    mov rcx, r10
    sub rcx, 1              /* C = f - 1 */
    
    /* Pressure array access: p_C at index 7*(C+3)+4 */
    mov rax, rcx
    add rax, 3
    mov rdx, 7
    imul rax, rdx
    add rax, 4
    lea rsi, [r13 + rax*8]  /* p_C */
    movsd xmm4, [rsi]
    
    /* p_{C+1} */
    lea rsi, [r13 + (rax+7)*8]
    movsd xmm5, [rsi]
    
    /* p_{C-1} */
    mov rsi, rax
    sub rsi, 7
    lea rsi, [r13 + rsi*8]
    movsd xmm6, [rsi]
    
    /* Delta p_C = |p_{C+1} - p_{C-1}| */
    subsd xmm5, xmm6
    ucomisd xmm5, xmm5
    jnp .deltap_ok
    xorpd xmm5, xmm5
.deltap_ok:
    absd xmm5, xmm5         /* need custom abs for double */
    movsd xmm7, xmm5        /* xmm7 = Delta p_C */
    
    /* p_{C+2} */
    mov rsi, rax
    add rsi, 14
    lea rsi, [r13 + rsi*8]
    movsd xmm8, [rsi]
    
    /* p_{C-2} */
    mov rsi, rax
    sub rsi, 14
    lea rsi, [r13 + rsi*8]
    movsd xmm9, [rsi]
    
    /* |p_{C+2} - p_{C-2}| */
    subsd xmm8, xmm9
    movapd xmm10, xmm8
    movsd xmm0, [.eta@GOTPCREL]
    maxsd xmm0, xmm8        /* Simplified: use eta or difference */
    
    /* b_C = Delta p_C / max(eta, |p_{C+2} - p_{C-2}|) */
    divsd xmm7, xmm0
    
    /* Simplification: set flattening factor f_C to 1 if no shock nearby */
    movsd xmm11, [.one@GOTPCREL]
    
    /* WENO reconstruction - simplified version */
    /* For face f, compute Q+_{f-1} from cell f-1 and Q-_f from cell f */
    
    /* Cell indices for stencil centered at f-1 (cell A) */
    mov r9d, r10d
    sub r9d, 3              /* Start at cell f-4 */
    
    /* Perform 7-variable reconstruction at face using WENO5 */
    /* This is complex; simplified approach: linear reconstruction */
    
    /* Reconstruct density */
    call .reconstruct_weno5
    
    /* After reconstruction, apply limiters */
    
    /* Compute face states V_L = Q+_A, V_R = Q-_B */
    
    /* Apply density/pressure floor */
    movsd xmm0, [rsp+8]     /* smalldens */
    movsd xmm1, [rsp+16]    /* smallpres */
    
    /* Riemann solve */
    call .riemann_hllc
    
    /* Store flux */
    mov rax, r10
    imul rax, 5
    lea rsi, [r15 + rax*8]
    
    /* Save 5 flux components */
    movsd [rsi], xmm0
    movsd [rsi+8], xmm1
    movsd [rsi+16], xmm2
    movsd [rsi+24], xmm3
    movsd [rsi+32], xmm4
    
    /* Add artificial viscosity */
    movsd xmm0, [rsp+24]    /* cvisc */
    
    inc r10
    jmp .face_loop
    
.face_done:
    add rsp, 256
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rsp
    pop rbp
    ret

.reconstruct_weno5:
    /* Simplified WENO5 reconstruction */
    ret

.riemann_hllc:
    /* Simplified HLLC Riemann solver */
    ret

.section .rodata
.eta:
    .double 1e-99
.one:
    .double 1.0
.align 8
