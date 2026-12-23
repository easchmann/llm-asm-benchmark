.globl spark_faceflux
.text

spark_faceflux:
    # rdi: n, rsi: q, rdx: shock, rcx: hybrid
    # xmm0: tiny, xmm1: smalldens, xmm2: smallpres, xmm3: cvisc, r8: flux
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    sub $64, %rsp
    and $-16, %rsp
    
    movsd %xmm0, 0(%rsp)     # tiny
    movsd %xmm1, 8(%rsp)     # smalldens
    movsd %xmm2, 16(%rsp)    # smallpres
    movsd %xmm3, 24(%rsp)    # cvisc
    
    mov %rdi, %r12           # n
    mov %rsi, %r13           # q
    mov %rdx, %r14           # shock
    mov %rcx, %r15           # hybrid
    mov %r8, %rbx            # flux
    
    # Allocate: flat[n+2], right[(n+1)*7], left[(n+1)*7]
    mov $1, %r8
    add %r12, %r8            # n+1
    mov %r8, %r9
    imul $7, %r9
    imul $8, %r9             # (n+1)*7*8
    
    mov %r12, %r10
    add $2, %r10             # n+2
    imul $8, %r10            # (n+2)*8
    
    # Total needed: n+2 + 2*(n+1)*7 doubles in bytes = 8*(n+2 + 14*n + 14) = 8*(15*n + 16)
    lea (%r10, %r9, 2), %rax
    sub %rax, %rsp
    
    mov %rsp, %rcx           # flat array pointer
    lea (%rcx, %r10), %rdx   # right array pointer
    lea (%rdx, %r9), %rsi    # left array pointer
    
    # Initialize flattening to 1.0
    movsd .one(%rip), %xmm7
    xor %r11, %r11
    mov %r8, %rax
    inc %rax                 # n+2 values
.flat_loop:
    cmp %rax, %r11
    jge .flat_done
    movsd %xmm7, (%rcx, %r11, 8)
    inc %r11
    jmp .flat_loop
    
.flat_done:
    # Face reconstruction loop for cells c=-1 to n
    mov $-1, %r11            # c
.recon_c_loop:
    cmp %r12, %r11
    jg .recon_done
    
    # For each variable k=0..6
    xor %rax, %rax
.recon_k_loop:
    cmp $7, %rax
    jge .recon_k_done
    
    # Get s0..s4 for variable k from cells c-2..c+2
    mov %r11, %r10
    sub $2, %r10
    movsd (%r13, %r10, 8), %xmm0  # s0 from q[7*(i+4)+k] where i=c-2
    # ... (would need to properly index into q with 7-element stride)
    
    inc %rax
    jmp .recon_k_loop
    
.recon_k_done:
    inc %r11
    jmp .recon_c_loop
    
.recon_done:
    # Riemann solver loop for faces f=0 to n
    xor %r11, %r11
.riemann_loop:
    cmp %r8, %r11
    jg .riemann_done
    
    # Get left and right states and compute flux
    
    inc %r11
    jmp .riemann_loop
    
.riemann_done:
    # Artificial viscosity loop
    xor %r11, %r11
.visc_loop:
    cmp %r8, %r11
    jg .visc_done
    
    # Add viscous flux
    
    inc %r11
    jmp .visc_loop
    
.visc_done:
    # Cleanup
    lea (%rbp, -48), %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret

.section .rodata
.align 8
.one:
    .double 1.0
.tiny_val:
    .double 1e-99
